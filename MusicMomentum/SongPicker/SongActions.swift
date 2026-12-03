//
//  SongActions.swift
//  MusicMomentum
//

import MusicKit
import SwiftData
import SwiftUI

/// A song row's context menu in the picker: browse from it to its album or
/// artist, or leave for Music. In the Search tab it also offers Practise and
/// Save & Practise, whichever the tap is set to, so the other is a long press
/// away, beside Add to List; in a sheet, choosing stays the row's tap and the
/// sheet's Open or Add.
struct SongActions: View {
    /// A saved song's `Song` is looked up only once an item is picked.
    let resolve: @MainActor () async -> Song?
    /// Saving a saved song does nothing, so it's offered only Practise.
    var saved: SavedSong?
    /// Set for a song from search, which Add to List saves on first use.
    private var song: Song?

    @Environment(\.pickerNavigator) private var navigator
    @Environment(\.songPick) private var pick
    @Environment(\.openURL) private var openURL
    @Environment(\.modelContext) private var modelContext

    init(song: Song) {
        self.song = song
        resolve = { song }
    }

    init(saved: SavedSong, resolve: @escaping @MainActor () async -> Song?) {
        self.saved = saved
        self.resolve = resolve
    }

    var body: some View {
        if let pick {
            Button("Practise", systemImage: "guitars") {
                Task { if let song = await resolve() { pick.practise(song) } }
            }
            if saved == nil {
                Button("Save & Practise", systemImage: "bookmark") {
                    Task { if let song = await resolve() { pick.saveAndPractise(song) } }
                }
            }
            if let save = saveForList {
                SavedListMenu(
                    song: saved ?? song.flatMap { SavedSong.find(song: $0, in: modelContext) },
                    save: save, lists: pick.lists
                ) {
                    pick.newList(save)
                }
            }
            Divider()
        }
        if let navigator {
            Button("Go to Album", systemImage: "square.stack") {
                Task { if let song = await resolve() { await navigator.goToAlbum(of: song) } }
            }
            Button("Go to Artist", systemImage: "music.microphone") {
                Task { if let song = await resolve() { await navigator.goToArtist(of: song) } }
            }
            Divider()
            Button("Open in Music", systemImage: "arrow.up.forward.app") {
                Task { await openInMusic(navigator) }
            }
        }
    }

    private var saveForList: (@MainActor () -> SavedSong)? {
        if let saved { return { saved } }
        guard let song else { return nil }
        let context = modelContext
        return { SavedSong.findOrSave(song: song, in: context) }
    }

    private func openInMusic(_ navigator: PickerNavigator) async {
        guard let song = await resolve() else { return }
        do {
            if let url = try await navigator.musicURL(for: song) {
                openURL(url)
            } else {
                navigator.failure = "\u{201C}\(song.title)\u{201D} isn't in Apple Music, so Music can't open it."
            }
        } catch {
            navigator.failure = error.localizedDescription
        }
    }
}
