//
//  SongActions.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// A song row's context menu in the picker: browse from it to its album or
/// artist, or leave for Music. Choosing the song stays the row's own tap and
/// the sheet's Open or Add.
struct SongActions: View {
    /// A saved song's `Song` is looked up only once an item is picked.
    let resolve: @MainActor () async -> Song?

    @Environment(\.pickerNavigator) private var navigator
    @Environment(\.openURL) private var openURL

    init(song: Song) {
        resolve = { song }
    }

    init(resolve: @escaping @MainActor () async -> Song?) {
        self.resolve = resolve
    }

    var body: some View {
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
