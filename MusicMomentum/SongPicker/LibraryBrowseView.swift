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
    @Environment(\.pickerClearsRows) private var clears
    #endif

    var body: some View {
        #if os(macOS)
        // Not a List, here or on iOS: the whole shelf was one of its rows,
        // so a right-click anywhere on it selected the row and showed the
        // first card's menu.
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                sections
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .arrowKeyLines(
            [Self.shelves.map { PickerRow(id: $0.page, target: .page($0.page)) }]
                + recent.map { [PickerRow(id: $0.id, target: .saved($0))] }
        )
        .modifier(RetriesRecentlyPlayed(load: loadRecentlyPlayed, scenePhase: scenePhase))
        #else
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) { sections }
                .padding(.bottom, 24)
        }
        .background {
            if !clears { Color.systemGroupedBackground.ignoresSafeArea() }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 600 } action: { isWide = $0 }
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
            BrowseSection {
                PickerLink(LibraryPage.recentlyPlayed) {
                    SectionTitle("Played in Music", showsChevron: true)
                }
                .buttonStyle(.plain)
            } content: {
                if let recentlyPlayed, recentlyPlayed.isEmpty {
                    Text("Songs you play in Music show up here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, shelfInset)
                        .padding(.vertical, 6)
                } else {
                    RecentlyPlayedShelf(songs: recentlyPlayed, inset: shelfInset, onSelect: onSelect)
                }
            }
        }

        BrowseSection {
            SectionTitle("Your Library")
        } content: {
            if isWideLayout {
                LibraryTiles(shelves: Self.shelves)
            } else {
                libraryRows
            }
        }

        if !recent.isEmpty {
            BrowseSection {
                SectionTitle("Practised Lately")
            } content: {
                practisedLately
            }
        }
    }

    @ViewBuilder
    private var libraryRows: some View {
        #if os(macOS)
        LibraryTiles(shelves: Self.shelves)
            .pickerRowWidth()
        #else
        BrowseCard {
            ForEach(Array(Self.shelves.enumerated()), id: \.element.page) { index, shelf in
                if index > 0 { separator(after: 30) }
                PickerLink(shelf.page) {
                    ShelfRow(title: shelf.title, systemImage: shelf.systemImage)
                        .padding(.horizontal, rowInset)
                        .padding(.vertical, 7)
                }
                .buttonStyle(BrowseRowStyle())
            }
        }
        #endif
    }

    @ViewBuilder
    private var practisedLately: some View {
        #if os(macOS)
        ForEach(recent) { song in
            SavedPickRow(song: song, onSelect: onSelect)
        }
        #else
        BrowseCard {
            if isWideLayout {
                // Two to a row, each with its own separator.
                ForEach(Array(stride(from: 0, to: recent.count, by: 2)), id: \.self) { start in
                    HStack(alignment: .top, spacing: 28) {
                        ForEach(recent[start..<min(start + 2, recent.count)]) { song in
                            VStack(spacing: 0) {
                                if start > 0 { Divider().padding(.leading, 50) }
                                savedRow(song)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        if start + 1 == recent.count {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                        }
                    }
                    .padding(.horizontal, rowInset)
                }
            } else {
                ForEach(Array(recent.enumerated()), id: \.element.id) { index, song in
                    if index > 0 { separator(after: 38) }
                    savedRow(song).padding(.horizontal, rowInset)
                }
            }
        }
        #endif
    }

    #if os(iOS)
    private func savedRow(_ song: SavedSong) -> some View {
        SavedPickRow(song: song, onSelect: onSelect)
            .padding(.vertical, 9)
    }

    /// Starts under the name, past the artwork or icon, as a List's does.
    private func separator(after leading: CGFloat) -> some View {
        Divider().padding(.leading, rowInset + leading + 12)
    }

    private var rowInset: CGFloat { BrowseCard.rowInset(clears: clears) }
    #endif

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

    private var shelfInset: CGFloat {
        #if os(macOS)
        6
        #else
        BrowseCard.contentInset(clears: clears)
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

// MARK: - Sections

/// A `Section` on the Mac's page; on iOS, where the page isn't a List
/// either, a heading over its content as a grouped List draws one.
private struct BrowseSection<Header: View, Content: View>: View {
    let header: Header
    let content: Content

    #if os(iOS)
    @Environment(\.pickerClearsRows) private var clears
    #endif

    init(@ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content) {
        self.header = header()
        self.content = content()
    }

    var body: some View {
        #if os(macOS)
        Section { content } header: { header }
        #else
        VStack(alignment: .leading, spacing: 8) {
            header
                .font(.headline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, BrowseCard.contentInset(clears: clears))
            content
        }
        .padding(.top, 22)
        #endif
    }
}

#if os(iOS)
/// The highlight a List row shows while it's pressed.
private struct BrowseRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .background(configuration.isPressed ? Color.secondarySystemFill : .clear)
    }
}
#endif

// MARK: - Shelf rows

#if os(iOS)
private struct ShelfRow: View {
    let title: LocalizedStringKey
    let systemImage: String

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
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.tertiaryLabel)
        }
        .accessibilityElement(children: .combine)
    }
}
#endif

/// Your Library's four shelves across one row on the Mac and a wide iPad
/// page, as Music's Library tiles are. Beside the card they're glass, as the list chips
/// are, since a system fill over the cover's glow read as disabled.
private struct LibraryTiles: View {
    let shelves: [LibraryBrowseView.Shelf]

    @Environment(\.pickerClearsRows) private var clears
    @Environment(\.pickerNavigator) private var navigator
    #if os(macOS)
    @Environment(\.pickedSong) private var picked
    @State private var hovered: LibraryPage?
    #endif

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
        // ground, edge to edge with the cards below: inside a card they
        // were boxes in a box.
        #if os(macOS)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        #else
        .padding(.horizontal, clears ? 20 : 16)
        .padding(.bottom, 4)
        #endif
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
        #if os(macOS)
        .background(
            .primary.opacity(picked?.page == shelf.page ? 0.18 : hovered == shelf.page ? 0.12 : 0.07),
            in: .rect(cornerRadius: 12)
        )
        .contentShape(.rect(cornerRadius: 12))
        .onHover { hovered = $0 ? shelf.page : hovered == shelf.page ? nil : hovered }
        #else
        .tileSurface(clears: clears)
        .contentShape(.rect(cornerRadius: 16))
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .combine)
    }
}

#if os(iOS)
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

#endif

// MARK: - Recently played

/// Covers across, as Music's own shelves are; the full list is a tap on the
/// heading away.
private struct RecentlyPlayedShelf: View {
    /// `nil` while loading, which draws blank cards of the same size.
    let songs: [Song]?
    let inset: CGFloat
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
            .padding(.horizontal, inset)
            .padding(.vertical, 6)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }
}

private struct RecentlyPlayedCard: View {
    let song: Song
    let onSelect: (Song) -> Void

    @Environment(\.pickedSong) private var picked

    var body: some View {
        menu
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
    }

    /// On iOS the long press lifts the same card a song row's does: the
    /// tile itself lifted with its title cut off at the cover's width.
    @ViewBuilder
    private var menu: some View {
        #if os(macOS)
        card.contextMenu { SongActions(song: song) }
        #else
        card.contextMenu { SongActions(song: song) } preview: { SongPreviewCard(song: song) }
        #endif
    }

    @ViewBuilder
    private var card: some View {
        #if os(macOS)
        label
            .contentShape(.rect)
            .onTapGesture(count: 2) { onSelect(song) }
            .simultaneousGesture(TapGesture().onEnded { picked?.pick(song) })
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
    let songs: [(String, String, String, Double)] = [
        ("1", "Little Wing", "Jimi Hendrix", 0.6), ("2", "Blackbird", "The Beatles", 0.75),
        ("3", "Count on Me", "Bruno Mars", 0.8), ("4", "Wonderwall", "Oasis", 0.9),
        ("5", "Tears in Heaven", "Eric Clapton", 0.7),
    ]
    for (id, title, artist, speed) in songs {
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
