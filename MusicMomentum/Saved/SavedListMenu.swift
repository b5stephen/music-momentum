//
//  SavedListMenu.swift
//  MusicMomentum
//
//  Created by Stephen Denekamp on 26/11/2026.
//

import SwiftData
import SwiftUI

/// Submenu items for toggling a song's membership across `PracticeList`s.
/// A song from search isn't saved yet: `song` is `nil` and `save` saves it
/// the first time it's added, since lists hold only saved songs.
struct SavedListMenu<MenuLabel: View>: View {
    let song: SavedSong?
    let save: @MainActor () -> SavedSong
    let lists: [PracticeList]
    let onNewList: () -> Void
    @ViewBuilder let label: () -> MenuLabel

    @Environment(\.modelContext) private var modelContext
    @Environment(\.listToast) private var toast

    var body: some View {
        Menu {
            ForEach(lists) { list in
                let included = song?.isInList(list) ?? false
                Button {
                    if let song, included {
                        PracticeList.remove([song], from: list, in: modelContext)
                        toast?.show(ListToast.removed(from: list))
                    } else {
                        PracticeList.add([save()], to: list, in: modelContext)
                        toast?.show(ListToast.added(to: list))
                    }
                } label: {
                    if included {
                        Label(list.name, systemImage: "checkmark")
                    } else {
                        Text(list.name)
                    }
                }
            }
            if !lists.isEmpty { Divider() }
            Button {
                onNewList()
            } label: {
                Label("New List\u{2026}", systemImage: "plus")
            }
        } label: {
            label()
        }
    }
}

extension SavedListMenu where MenuLabel == Label<Text, Image> {
    init(song: SavedSong?, save: @escaping @MainActor () -> SavedSong, lists: [PracticeList], onNewList: @escaping () -> Void) {
        self.init(song: song, save: save, lists: lists, onNewList: onNewList) {
            Label("Add to List", systemImage: "folder.badge.plus")
        }
    }

    init(song: SavedSong, lists: [PracticeList], onNewList: @escaping () -> Void) {
        self.init(song: song, save: { song }, lists: lists, onNewList: onNewList)
    }
}

#Preview("In one of two lists") {
    let container = try! AppSchema.inMemoryContainer()
    let context = container.mainContext
    let song = SavedSong.save(songID: "1", title: "Blackbird", artistName: "The Beatles", artworkData: nil, speed: 0.75, in: context)
    let acoustic = PracticeList.create(name: "Acoustic", in: context)
    let blues = PracticeList.create(name: "Blues", in: context)
    PracticeList.add([song], to: acoustic, in: context)

    return SavedListMenu(song: song, lists: [acoustic, blues]) {}
        .padding()
        .modelContainer(container)
}

#Preview("No lists") {
    let container = try! AppSchema.inMemoryContainer()
    let song = SavedSong.save(songID: "1", title: "Blackbird", artistName: "The Beatles", artworkData: nil, speed: 0.75, in: container.mainContext)

    return SavedListMenu(song: song, lists: []) {}
        .padding()
        .modelContainer(container)
}
