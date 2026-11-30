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
    @Environment(\.pickerNavigator) private var navigator
    @Environment(\.openURL) private var openURL
    @AppStorage(TapChoice.storageKey) private var tapChoice = TapChoice.practise
    @State private var asking: Song?

    func body(content: Content) -> some View {
        content
            .environment(\.songPick, SongPick(choose: choose, practise: practise, saveAndPractise: saveAndPractise))
            .sheet(item: $asking) { song in
                SongCard(
                    title: song.title,
                    artistName: song.artistName,
                    facts: SongCard.facts(album: song.albumTitle, duration: song.duration),
                    artwork: song.artwork,
                    songID: song.id.rawValue,
                    isSaved: SavedSong.find(song: song, in: modelContext) != nil,
                    practise: { asking = nil; practise(song) },
                    saveAndPractise: { asking = nil; saveAndPractise(song) },
                    browse: navigator.map { navigator in
                        SongCard.Browse(
                            album: { await navigator.goToAlbum(of: song) },
                            artist: { await navigator.goToArtist(of: song) },
                            music: {
                                if let url = try? await navigator.musicURL(for: song) { openURL(url) }
                            }
                        )
                    }
                )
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
/// Save & Practise would do for it. Nothing here is coral: two tinted
/// buttons and three coral links made the card all accent, and the
/// call-to-action style's padding wrapped Save & Practise onto two lines.
/// Takes plain values, since `Song` has no public initialiser to preview with.
private struct SongCard: View {
    struct Browse {
        var album: @MainActor () async -> Void
        var artist: @MainActor () async -> Void
        var music: @MainActor () async -> Void
    }

    let title: String
    let artistName: String
    let facts: String
    var artwork: Artwork?
    let songID: String
    let isSaved: Bool
    let practise: () -> Void
    let saveAndPractise: () -> Void
    /// `nil` outside a picker, where there's no stack to push onto.
    var browse: Browse?

    @Environment(\.dismiss) private var dismiss
    /// Measured, so the sheet fits the card at any text size; a fixed
    /// height cut off Open in Music.
    @State private var height: CGFloat = 330

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                CoverArt(artwork: artwork, songID: songID, side: 72, radius: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .lineLimit(2)
                    Text(artistName)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(facts)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 10) {
                CardButton(title: "Practise", systemImage: "guitars", action: practise)
                if !isSaved {
                    CardButton(title: "Save & Practise", systemImage: "bookmark", action: saveAndPractise)
                }
            }

            if let browse {
                VStack(spacing: 0) {
                    CardLink(title: "Go to Album", systemImage: "square.stack", chevron: true) {
                        leave(for: browse.album)
                    }
                    Divider()
                    CardLink(title: "Go to Artist", systemImage: "music.microphone", chevron: true) {
                        leave(for: browse.artist)
                    }
                    Divider()
                    CardLink(title: "Open in Music", systemImage: "arrow.up.forward.app", chevron: false) {
                        Task { await browse.music() }
                    }
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 26)
        .padding(.bottom, 8)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }

    static func facts(album: String?, duration: TimeInterval?) -> String {
        var parts: [String] = []
        if let album { parts.append(album) }
        if let duration {
            parts.append(Duration.seconds(duration).formatted(.time(pattern: .minuteSecond)))
        }
        return parts.joined(separator: " · ")
    }

    private func leave(for go: @escaping @MainActor () async -> Void) {
        dismiss()
        Task { await go() }
    }
}

/// A neutral capsule, as Practice's nudges and cues are: neither action is
/// the one to shout about.
private struct CardButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(.fill.tertiary, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}

private struct CardLink: View {
    let title: String
    let systemImage: String
    let chevron: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
                Text(title)
                Spacer(minLength: 0)
                if chevron {
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Previews

#Preview("Ask each time") {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            SongCard(
                title: "Infatuation", artistName: "SG Lewis",
                facts: SongCard.facts(album: "AudioLust & HigherLove", duration: 218),
                songID: "1", isSaved: false, practise: {}, saveAndPractise: {},
                browse: .init(album: {}, artist: {}, music: {})
            )
        }
}

#Preview("Ask each time, saved") {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            SongCard(
                title: "Little Wing", artistName: "Jimi Hendrix",
                facts: SongCard.facts(album: "Axis: Bold as Love", duration: 145),
                songID: "1", isSaved: true, practise: {}, saveAndPractise: {},
                browse: .init(album: {}, artist: {}, music: {})
            )
        }
}
