//
//  PractisePicking.swift
//  MusicMomentum
//

import MusicKit
import SwiftData
import SwiftUI

extension View {
    /// Makes a pick load the song, saving it first if the person asked to,
    /// and then `onPractise` (which switches to Practice). Choosing never
    /// starts playback. Goes outside the picker's stack.
    func practisePicking(controller: PlaybackController, onPractise: @escaping () -> Void) -> some View {
        modifier(PractisePicking(controller: controller, onPractise: onPractise))
    }
}

private struct PractisePicking: ViewModifier {
    let controller: PlaybackController
    let onPractise: () -> Void

    @Environment(\.modelContext) private var modelContext
    @AppStorage(TapChoice.storageKey) private var tapChoice = TapChoice.practise
    @State private var asking: Song?

    func body(content: Content) -> some View {
        content
            .environment(\.songPick, SongPick(choose: choose, practise: practise, saveAndPractise: saveAndPractise))
            .sheet(item: $asking) { song in
                SongCard(song: song, isSaved: SavedSong.find(song: song, in: modelContext) != nil) {
                    asking = nil
                    practise(song)
                } saveAndPractise: {
                    asking = nil
                    saveAndPractise(song)
                }
            }
    }

    private func choose(_ song: Song) {
        switch tapChoice {
        case .practise: practise(song)
        case .saveAndPractise: saveAndPractise(song)
        case .ask: asking = song
        }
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

/// Ask Each Time's question: the song, its two ways into Practice, and where
/// it can be browsed from. A saved song has only Practise, which is all
/// Save & Practise would do for it.
private struct SongCard: View {
    let song: Song
    let isSaved: Bool
    let practise: () -> Void
    let saveAndPractise: () -> Void

    @Environment(\.pickerNavigator) private var navigator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                CoverArt(artwork: song.artwork, songID: song.id.rawValue, side: 88, radius: 10)
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title)
                        .font(.title3.bold())
                        .lineLimit(2)
                    Text(song.artistName)
                        .foregroundStyle(.secondary)
                    Text(facts)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 10) {
                Button("Practise", action: practise)
                    .frame(maxWidth: .infinity)
                if !isSaved {
                    Button("Save & Practise", action: saveAndPractise)
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(CallToActionButtonStyle())

            if let navigator {
                HStack(spacing: 20) {
                    Button("Go to Album") { browse { await navigator.goToAlbum(of: song) } }
                    Button("Go to Artist") { browse { await navigator.goToArtist(of: song) } }
                    Spacer(minLength: 0)
                    Button("Open in Music", systemImage: "arrow.up.forward.app") {
                        Task {
                            if let url = try? await navigator.musicURL(for: song) { openURL(url) }
                        }
                    }
                    .labelStyle(.iconOnly)
                    .accessibilityLabel("Open in Music")
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.accentText)
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 12)
        .presentationDetents([.height(260)])
        .presentationDragIndicator(.visible)
    }

    private var facts: String {
        var parts: [String] = []
        if let album = song.albumTitle { parts.append(album) }
        if let duration = song.duration {
            parts.append(Duration.seconds(duration).formatted(.time(pattern: .minuteSecond)))
        }
        return parts.joined(separator: " · ")
    }

    private func browse(_ go: @escaping @MainActor () async -> Void) {
        dismiss()
        Task { await go() }
    }
}
