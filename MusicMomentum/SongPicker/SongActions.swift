//
//  SongActions.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// A song row's context menu in the picker: browse from it to its album or
/// artist, or leave for Music. In the Search tab it also offers Practise and
/// Save & Practise, whichever the tap is set to, so the other is a long press
/// away; in a sheet, choosing stays the row's tap and the sheet's Open or Add.
struct SongActions: View {
    /// A saved song's `Song` is looked up only once an item is picked.
    let resolve: @MainActor () async -> Song?
    /// Saving a saved song does nothing, so it's offered only Practise.
    var isSaved = false

    @Environment(\.pickerNavigator) private var navigator
    @Environment(\.songPick) private var pick
    @Environment(\.openURL) private var openURL

    init(song: Song) {
        resolve = { song }
    }

    init(isSaved: Bool = false, resolve: @escaping @MainActor () async -> Song?) {
        self.isSaved = isSaved
        self.resolve = resolve
    }

    var body: some View {
        if let pick {
            Button("Practise", systemImage: "guitars") {
                Task { if let song = await resolve() { pick.practise(song) } }
            }
            if !isSaved {
                Button("Save & Practise", systemImage: "bookmark") {
                    Task { if let song = await resolve() { pick.saveAndPractise(song) } }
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
