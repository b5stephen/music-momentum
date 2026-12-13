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
    /// rather than coming back empty. The section then goes, heading and
    /// all: a "Couldn't reach Apple Music" there was all some people saw of
    /// it, since one failed request stood for the rest of the session.
    @State private var recentlyPlayedFailed = false
    @State private var isLoadingRecentlyPlayed = false
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @Environment(\.besideCardSide) private var besideCardSide
    #endif

    private static let shelfLimit = 12
    #if os(iOS)
    /// Beside the floating card and on an upright iPad the phone's rows ran
    /// a chevron or a speed the width of the page from its name.
    @State private var isWide = false
    private static let wideWidth: CGFloat = 600
    #endif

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
        .modifier(RetriesRecentlyPlayed(load: loadRecentlyPlayed, scenePhase: scenePhase))
        #else
        List { Group { sections }.pickerRows() }
            .onGeometryChange(for: Bool.self) { $0.size.width >= Self.wideWidth } action: { isWide = $0 }
            .modifier(RetriesRecentlyPlayed(load: loadRecentlyPlayed, scenePhase: scenePhase))
            // Beside the card Search stays built while Saved shows, so
            // switching back isn't an appearance.
            .onChange(of: besideCardSide?.wrappedValue) { _, side in
                if side == .search { Task { await loadRecentlyPlayed() } }
            }
        #endif
    }

    @ViewBuilder
    private var sections: some View {
        #if os(iOS)
        PlayingInMusicSection(onSelect: onSelect)
        #endif

        if !recentlyPlayedFailed {
        Section {
            Group {
                if let recentlyPlayed, recentlyPlayed.isEmpty {
                    Text("Songs you play in Music show up here.")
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
        }

        Section {
            if isWideLayout {
                LibraryTiles(shelves: Self.shelves)
            } else {
                ForEach(Self.shelves, id: \.page) { shelf in
                    shelfLink(shelf.title, systemImage: shelf.systemImage, to: shelf.page)
                }
            }
        } header: {
            SectionTitle("Your Library")
        }

        if !recent.isEmpty {
            Section {
                if isWideLayout {
                    // Two to a row, each keeping its own tap and menu.
                    ForEach(Array(stride(from: 0, to: recent.count, by: 2)), id: \.self) { start in
                        HStack(spacing: 28) {
                            ForEach(recent[start..<min(start + 2, recent.count)]) { song in
                                SavedPickRow(song: song, onSelect: onSelect)
                                    .frame(maxWidth: .infinity)
                            }
                            if start + 1 == recent.count {
                                Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                            }
                        }
                        // The row's own separator started under the first
                        // name and ran on through the second column.
                        .listRowSeparator(.hidden)
                    }
                } else {
                    ForEach(recent) { song in
                        SavedPickRow(song: song, onSelect: onSelect)
                    }
                }
            } header: {
                SectionTitle("Practised Lately")
            }
        }
    }

    private var isWideLayout: Bool {
        #if os(iOS)
        isWide
        #else
        false
        #endif
    }

    fileprivate struct Shelf {
        let title: LocalizedStringKey
        let systemImage: String
        let page: LibraryPage
    }

    private static let shelves = [
        Shelf(title: "Artists", systemImage: "music.microphone", page: .artists),
        Shelf(title: "Albums", systemImage: "square.stack", page: .albums),
        Shelf(title: "Playlists", systemImage: "music.note.list", page: .playlists),
        Shelf(title: "Songs", systemImage: "music.note", page: .songs),
    ]

    #if os(macOS)
    private static let shelfInset: CGFloat = 6
    #else
    private static let shelfInset: CGFloat = 20
    #endif

    @ViewBuilder
    private func shelfLink(_ title: LocalizedStringKey, systemImage: String, to page: LibraryPage) -> some View {
        let link = NavigationLink(value: page) {
            ShelfRow(title: title, systemImage: systemImage)
        }
        #if os(macOS)
        link.buttonStyle(.plain)
        #else
        link
        #endif
    }

    /// Six fill the wide page's two columns in the height three rows took.
    private var recent: [SavedSong] {
        Array(saved.prefix(isWideLayout ? 6 : 3))
    }

    /// Failing quietly, by dropping the section: it's a shortcut, and the
    /// shelves below still reach everything. Asked again on every way back
    /// to the page until it lands.
    private func loadRecentlyPlayed() async {
        guard recentlyPlayed == nil || recentlyPlayedFailed, !isLoadingRecentlyPlayed else { return }
        isLoadingRecentlyPlayed = true
        defer { isLoadingRecentlyPlayed = false }
        var request = MusicRecentlyPlayedRequest<Song>()
        request.limit = Self.shelfLimit
        let songs: [Song]
        do {
            songs = Array(try await request.response().items)
            recentlyPlayedFailed = false
        } catch {
            recentlyPlayedFailed = true
            recentlyPlayed = []
            return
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

/// First shown, shown again (the tab reselected, a page popped back to)
/// and the app back in front.
private struct RetriesRecentlyPlayed: ViewModifier {
    let load: () async -> Void
    let scenePhase: ScenePhase

    func body(content: Content) -> some View {
        content
            .task { await load() }
            .onAppear { Task { await load() } }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await load() } }
            }
    }
}

// MARK: - Shelf sizes

private struct ShelfRow: View {
    let title: LocalizedStringKey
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

/// Your Library's four shelves across one row on a wide page, as Music's
/// Library tiles are. Beside the card they're glass, as the list chips
/// are, since a system fill over the cover's glow read as disabled.
private struct LibraryTiles: View {
    let shelves: [LibraryBrowseView.Shelf]

    @Environment(\.pickerClearsRows) private var clears
    @Environment(\.pickerNavigator) private var navigator
    private static let inset: CGFloat = 20

    /// Buttons that push, not `NavigationLink`s, which a List gives a
    /// chevron each, trailing every tile.
    var body: some View {
        HStack(spacing: 12) {
            ForEach(shelves, id: \.page) { shelf in
                Button {
                    navigator?.path.append(shelf.page)
                } label: {
                    tile(shelf)
                }
                .buttonStyle(.plain)
            }
        }
        // In the tab the tiles are cards of their own on the grouped
        // ground, edge to edge with the cards below: inside the section's
        // card they were boxes in a box.
        .listRowInsets(EdgeInsets(top: 4, leading: clears ? Self.inset : 0, bottom: 8, trailing: clears ? Self.inset : 0))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private func tile(_ shelf: LibraryBrowseView.Shelf) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: shelf.systemImage)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.tint)
                .frame(height: 24)
            Text(shelf.title)
                .font(.body.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .tileSurface(clears: clears)
        .contentShape(.rect(cornerRadius: 16))
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    @ViewBuilder
    func tileSurface(clears: Bool) -> some View {
        if clears {
            glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        } else {
            background(Color.secondarySystemGroupedBackground, in: .rect(cornerRadius: 16))
        }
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
        CoverTile(artwork: song.artwork, title: song.title, subtitle: song.artistName, side: Self.side, isPicked: isPicked)
    }

    static var placeholder: some View {
        CoverTile.placeholder(side: side)
    }

    #if os(macOS)
    private static let side: CGFloat = 96
    #else
    private static let side: CGFloat = 112
    #endif
}

// MARK: - Previews

#Preview("Browse root, wide", traits: .fixedLayout(width: 760, height: 900)) {
    let container = try! AppSchema.inMemoryContainer()
    let context = ModelContext(container)
    for (id, title, artist, speed) in [
        ("1", "Little Wing", "Jimi Hendrix", 0.6), ("2", "Blackbird", "The Beatles", 0.75),
        ("3", "Count on Me", "Bruno Mars", 0.8), ("4", "Wonderwall", "Oasis", 0.9),
        ("5", "Tears in Heaven", "Eric Clapton", 0.7),
    ] {
        SavedSong.save(songID: id, title: title, artistName: artist, artworkData: nil, speed: speed, in: context)
    }
    return NavigationStack {
        LibraryBrowseView { _ in }
            .navigationTitle("Search")
    }
    .modelContainer(container)
}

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
