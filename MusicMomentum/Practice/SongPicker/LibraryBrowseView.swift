//
//  LibraryBrowseView.swift
//  MusicMomentum
//
//  `MusicLibrarySearchRequest` needs a term; `MusicLibraryRequest` returns the
//  library itself, so the user can drill artist → album → song without typing.
//

import MusicKit
import SwiftData
import SwiftUI

struct LibraryBrowseView: View {
    let onSelect: (Song) -> Void

    /// Songs never played still fill the shelf, most recently changed first.
    @Query(sort: [
        SortDescriptor(\SavedSong.practicedAt, order: .reverse),
        SortDescriptor(\SavedSong.lastPracticed, order: .reverse),
    ])
    private var saved: [SavedSong]

    /// `nil` while loading. The section is there from the start either way,
    /// so the sections below don't jump down when the request lands.
    @State private var recentlyPlayed: [Song]?
    /// The list comes from Apple Music, not the device, so offline it fails
    /// rather than coming back empty, and says so.
    @State private var recentlyPlayedFailed = false

    private static let recentLimit = 3
    private static let shelfLimit = 12

    var body: some View {
        #if os(macOS)
        // Not a List: the whole shelf was one of its rows, so a right-click
        // anywhere on it selected the row and showed the first card's menu.
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                sections
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .task { await loadRecentlyPlayed() }
        #else
        List { sections }
            .task { await loadRecentlyPlayed() }
        #endif
    }

    @ViewBuilder
    private var sections: some View {
        #if os(iOS)
        PlayingInMusicSection(onSelect: onSelect)
        #endif

        Section {
            Group {
                if let recentlyPlayed, recentlyPlayed.isEmpty {
                    Text(recentlyPlayedFailed
                         ? "Couldn\u{2019}t reach Apple Music for what you\u{2019}ve played."
                         : "Songs you play in Music show up here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Self.shelfInset)
                        .padding(.vertical, 6)
                } else {
                    RecentlyPlayedShelf(songs: recentlyPlayed, onSelect: onSelect)
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        } header: {
            NavigationLink(value: LibraryPage.recentlyPlayed) {
                SectionTitle("Played in Music", showsChevron: true)
            }
            .buttonStyle(.plain)
        }

        Section {
            shelfLink("Artists", systemImage: "music.microphone", to: .artists)
            shelfLink("Albums", systemImage: "square.stack", to: .albums)
            shelfLink("Playlists", systemImage: "music.note.list", to: .playlists)
            shelfLink("Songs", systemImage: "music.note", to: .songs)
        } header: {
            SectionTitle("Your Library")
        }

        if !recent.isEmpty {
            Section {
                ForEach(recent) { song in
                    SavedPickRow(song: song, onSelect: onSelect)
                }
            } header: {
                SectionTitle("Practised Lately")
            }
        }
    }

    #if os(macOS)
    private static let shelfInset: CGFloat = 6
    #else
    private static let shelfInset: CGFloat = 20
    #endif

    @ViewBuilder
    private func shelfLink(_ title: String, systemImage: String, to page: LibraryPage) -> some View {
        let link = NavigationLink(value: page) {
            ShelfRow(title: title, systemImage: systemImage)
        }
        #if os(macOS)
        link.buttonStyle(.plain)
        #else
        link
        #endif
    }

    private var recent: [SavedSong] {
        Array(saved.prefix(Self.recentLimit))
    }

    /// Failing quietly, as an empty shelf: it's a shortcut, and the shelves
    /// below still reach everything.
    private func loadRecentlyPlayed() async {
        guard recentlyPlayed == nil else { return }
        var request = MusicRecentlyPlayedRequest<Song>()
        request.limit = Self.shelfLimit
        let songs: [Song]
        do {
            songs = Array(try await request.response().items)
        } catch {
            songs = []
            recentlyPlayedFailed = true
        }
        // Cards fade in over their placeholders; the one-line empty state
        // swaps in at once, as a cross-fade from the taller cards smeared.
        if songs.isEmpty {
            recentlyPlayed = songs
        } else {
            withAnimation(.snappy) { recentlyPlayed = songs }
        }
    }

}

// MARK: - Shelf sizes

private struct ShelfRow: View {
    let title: String
    let systemImage: String

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 7)
                .fill(.quaternary)
                .frame(width: 30, height: 30)
                .overlay {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .medium))
                }
            Text(title)
            Spacer(minLength: 8)
        }
        #if os(macOS)
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(.primary.opacity(isHovered ? 0.06 : 0), in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        #endif
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Recently played

/// Covers across, as Music's own shelves are; the full list is a tap on the
/// heading away.
private struct RecentlyPlayedShelf: View {
    /// `nil` while loading, which draws blank cards of the same size.
    let songs: [Song]?
    let onSelect: (Song) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 14) {
                if let songs {
                    ForEach(songs) { song in
                        RecentlyPlayedCard(song: song, onSelect: onSelect)
                    }
                } else {
                    ForEach(0..<6, id: \.self) { _ in
                        RecentlyPlayedCard.placeholder
                    }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, Self.inset)
            .padding(.vertical, 6)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }

    #if os(macOS)
    private static let inset: CGFloat = 6
    #else
    private static let inset: CGFloat = 20
    #endif
}

private struct RecentlyPlayedCard: View {
    let song: Song
    let onSelect: (Song) -> Void

    @Environment(\.pickedSong) private var picked

    var body: some View {
        card
            .contextMenu { SongActions(song: song) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var card: some View {
        #if os(macOS)
        label
            .contentShape(.rect)
            .onTapGesture(count: 2) { onSelect(song) }
            .simultaneousGesture(TapGesture().onEnded { picked?.song = song; picked?.savedID = nil })
        #else
        Button { onSelect(song) } label: { label }
            .buttonStyle(.plain)
        #endif
    }

    private var isPicked: Bool { picked?.song?.id == song.id }

    private var label: some View {
        VStack(alignment: .leading, spacing: 5) {
            Group {
                if let artwork = song.artwork {
                    ArtworkImage(artwork, width: Self.side, height: Self.side)
                } else {
                    Rectangle().fill(.quaternary)
                        .overlay { Image(systemName: "music.note").foregroundStyle(.secondary) }
                }
            }
            .frame(width: Self.side, height: Self.side)
            // What shows until the cover arrives.
            .background(.quaternary)
            .clipShape(.rect(cornerRadius: 8))
            .overlay {
                if isPicked {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.6), lineWidth: 2)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title)
                    .font(.footnote.weight(.medium))
                    .lineLimit(1)
                Text(song.artistName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: Self.side, alignment: .leading)
        }
    }

    static var placeholder: some View {
        VStack(alignment: .leading, spacing: 5) {
            RoundedRectangle(cornerRadius: 8)
                .fill(.quaternary)
                .frame(width: side, height: side)
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(.quaternary).frame(width: side * 0.8, height: 9)
                Capsule().fill(.quaternary).frame(width: side * 0.5, height: 9).opacity(0.6)
            }
            .padding(.top, 3)
        }
        .accessibilityHidden(true)
    }

    #if os(macOS)
    private static let side: CGFloat = 96
    #else
    private static let side: CGFloat = 112
    #endif
}

// MARK: - Previews

#Preview("Browse root") {
    let container = try! AppSchema.inMemoryContainer()
    SavedSong.save(
        songID: "1", title: "Little Wing", artistName: "Jimi Hendrix",
        artworkData: nil, speed: 0.6, in: ModelContext(container)
    )
    return NavigationStack {
        LibraryBrowseView { _ in }
            .navigationTitle("Choose Song")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }
    .modelContainer(container)
}
