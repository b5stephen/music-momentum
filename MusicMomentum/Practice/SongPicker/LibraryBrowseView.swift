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

    /// `nil` while loading. The section is there from the start either way:
    /// a section inserted above the others once the request landed is the
    /// kind of change that crashed the Mac's AppKit-backed list.
    @State private var recentlyPlayed: [Song]?

    private static let recentLimit = 3
    private static let shelfLimit = 12

    var body: some View {
        List {
            #if os(iOS)
            PlayingInMusicSection(onSelect: onSelect)
            #endif

            Section {
                Group {
                    if let recentlyPlayed, recentlyPlayed.isEmpty {
                        Text("Songs you play in Music show up here.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 6)
                    } else {
                        RecentlyPlayedShelf(songs: recentlyPlayed, onSelect: onSelect)
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } header: {
                NavigationLink {
                    recentlyPlayedList
                } label: {
                    HStack(spacing: 4) {
                        Text("Recently Played")
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }

            Section("Browse") {
                NavigationLink {
                    artistsList
                } label: {
                    ShelfRow(title: "Artists", systemImage: "music.microphone")
                }
                NavigationLink {
                    albumsList
                } label: {
                    ShelfRow(title: "Albums", systemImage: "square.stack")
                }
                NavigationLink {
                    playlistsList
                } label: {
                    ShelfRow(title: "Playlists", systemImage: "music.note.list")
                }
                NavigationLink {
                    songsList
                } label: {
                    ShelfRow(title: "Songs", systemImage: "music.note")
                }
            }

            if !recent.isEmpty {
                Section("Practising lately") {
                    ForEach(recent) { song in
                        SavedPickRow(song: song, onSelect: onSelect)
                    }
                }
            }
        }
        .task { await loadRecentlyPlayed() }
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
        let songs = (try? await request.response().items).map(Array.init) ?? []
        // Cards fade in over their placeholders; the one-line empty state
        // swaps in at once, as a cross-fade from the taller cards smeared.
        if songs.isEmpty {
            recentlyPlayed = songs
        } else {
            withAnimation(.snappy) { recentlyPlayed = songs }
        }
    }

    /// Practice in this app leaves no listening history
    /// (`affectsListeningHistory`), so this is what was played in Music.
    private var recentlyPlayedList: some View {
        PagedLibraryList(
            title: "Recently Played",
            shelf: "recently played songs",
            emptyTitle: "Nothing played lately",
            emptyMessage: "Songs you play in Music on this Apple ID show up here.",
            // Its collection claims a next batch, but asking for it is a
            // fatal error inside MusicKit ("non decodable music item type"),
            // so it's one request of the most it allows.
            pages: false
        ) {
            var request = MusicRecentlyPlayedRequest<Song>()
            request.limit = 30
            return try await request.response().items
        } row: { song in
            SongPickerRow(song: song, onSelect: onSelect) {
                SongRow(song: song, showsAlbum: true)
            }
        }
    }

    private var artistsList: some View {
        PagedLibraryList(
            title: "Artists",
            shelf: "artists",
            emptyTitle: "No artists yet",
            emptyMessage: "Artists you add to your library on this Apple ID show up here."
        ) {
            var request = MusicLibraryRequest<Artist>()
            request.sort(by: \.name, ascending: true)
            return try await request.response().items
        } row: { artist in
            NavigationLink {
                albumsList(by: artist)
            } label: {
                ArtistRow(artist: artist)
            }
        }
    }

    private func albumsList(by artist: Artist) -> some View {
        PagedLibraryList(
            title: artist.name,
            shelf: "albums",
            emptyTitle: "No albums yet",
            emptyMessage: "Nothing by this artist is in your library on this Apple ID."
        ) {
            var request = MusicLibraryRequest<Album>()
            request.filter(matching: \.artists, contains: artist)
            request.sort(by: \.title, ascending: true)
            return try await request.response().items
        } row: { album in
            NavigationLink {
                trackList(of: album)
            } label: {
                AlbumRow(album: album)
            }
        }
    }

    private var albumsList: some View {
        PagedLibraryList(
            title: "Albums",
            shelf: "albums",
            emptyTitle: "No albums yet",
            emptyMessage: "Albums you add to your library on this Apple ID show up here."
        ) {
            var request = MusicLibraryRequest<Album>()
            request.sort(by: \.title, ascending: true)
            return try await request.response().items
        } row: { album in
            NavigationLink {
                trackList(of: album)
            } label: {
                AlbumRow(album: album)
            }
        }
    }

    private var playlistsList: some View {
        PagedLibraryList(
            title: "Playlists",
            shelf: "playlists",
            emptyTitle: "No playlists yet",
            emptyMessage: "Playlists you make or follow on this Apple ID show up here."
        ) {
            var request = MusicLibraryRequest<Playlist>()
            request.sort(by: \.name, ascending: true)
            return try await request.response().items
        } row: { playlist in
            NavigationLink {
                trackList(of: playlist)
            } label: {
                PlaylistRow(playlist: playlist)
            }
        }
    }

    private var songsList: some View {
        PagedLibraryList(
            title: "Songs",
            shelf: "songs",
            emptyTitle: "No songs yet",
            emptyMessage: "Songs you add to your library on this Apple ID show up here."
        ) {
            var request = MusicLibraryRequest<Song>()
            request.sort(by: \.title, ascending: true)
            return try await request.response().items
        } row: { song in
            SongPickerRow(song: song, onSelect: onSelect) {
                SongRow(song: song, showsAlbum: true)
            }
        }
    }

    private func trackList(of album: Album) -> some View {
        trackList(title: album.title) {
            try await album.with([.tracks], preferredSource: .library).tracks ?? []
        }
    }

    private func trackList(of playlist: Playlist) -> some View {
        trackList(title: playlist.name) {
            try await playlist.with([.tracks], preferredSource: .library).tracks ?? []
        }
    }

    private func trackList(
        title: String,
        load: @escaping () async throws -> MusicItemCollection<Track>
    ) -> some View {
        PagedLibraryList(
            title: title,
            shelf: "tracks",
            emptyTitle: "No tracks here",
            emptyMessage: "This one has nothing in it to play.",
            load: load
        ) { track in
            // Music videos are greyed out rather than hidden so track numbers
            // don't appear to skip.
            if case .song(let song) = track {
                SongPickerRow(song: song, onSelect: onSelect) {
                    TrackRow(track: track)
                }
            } else {
                Button {} label: {
                    TrackRow(track: track)
                }
                .buttonStyle(.plain)
                .disabled(true)
            }
        }
    }
}

// MARK: - Shelf sizes

private struct ShelfRow: View {
    let title: String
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
        }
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
    private static let inset: CGFloat = 10
    #else
    private static let inset: CGFloat = 20
    #endif
}

private struct RecentlyPlayedCard: View {
    let song: Song
    let onSelect: (Song) -> Void

    @Environment(\.pickedSong) private var picked
    @Environment(\.saveTarget) private var target
    @Environment(\.saveFeedback) private var feedback
    @Environment(\.modelContext) private var modelContext
    @Environment(\.pickActionTitle) private var actionTitle

    var body: some View {
        card
            .contextMenu {
                Button(actionTitle) { onSelect(song) }
                if let target {
                    Button("Add to \(target.name)") {
                        target.add(song, in: modelContext)
                        feedback?.show("Added \u{201C}\(song.title)\u{201D} to \(target.name)")
                    }
                }
            }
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

// MARK: - Paging

/// Loads a `MusicItemCollection` a batch at a time, and owns the loading,
/// empty and failure states.
private struct PagedLibraryList<Item: MusicItem & Identifiable, Row: View>: View {
    let title: String
    /// Plural, lower case: "Couldn't load your albums".
    let shelf: String
    let emptyTitle: String
    let emptyMessage: String
    /// False for a collection whose `nextBatch()` can't be trusted.
    var pages = true
    let load: () async throws -> MusicItemCollection<Item>
    @ViewBuilder let row: (Item) -> Row

    /// `nil` until the first batch lands, as distinct from empty.
    @State private var items: MusicItemCollection<Item>?
    @State private var errorMessage: String?
    @State private var isLoadingMore = false

    var body: some View {
        Group {
            if let errorMessage {
                ContentUnavailableView {
                    Label("Couldn't load your \(shelf)", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Try Again") {
                        self.errorMessage = nil
                        Task { await loadFirstBatch() }
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                }
            } else if let items {
                if items.isEmpty {
                    ContentUnavailableView(
                        emptyTitle,
                        systemImage: "music.note",
                        description: Text(emptyMessage)
                    )
                } else {
                    List {
                        ForEach(items) { row($0) }
                        if pages, items.hasNextBatch {
                            // Rows are built lazily, so this only fetches once
                            // the user scrolls to it.
                            VStack(spacing: 12) {
                                SkeletonRow().opacity(0.5)
                                SkeletonRow().opacity(0.25)
                            }
                            .listRowSeparator(.hidden)
                            .task(id: items.count) { await loadMore() }
                        }
                    }
                    .listStyle(.plain)
                }
            } else {
                List(0..<5, id: \.self) { index in
                    SkeletonRow()
                        .opacity(1 - Double(index) * 0.18)
                        .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .allowsHitTesting(false)
                .accessibilityLabel("Loading \(shelf)")
            }
        }
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await loadFirstBatch() }
    }

    private func loadFirstBatch() async {
        guard items == nil else { return }
        do {
            items = try await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard pages, let current = items, current.hasNextBatch, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            if let next = try await current.nextBatch() {
                items? += next
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Same metrics as the real rows, so nothing moves when content arrives.
private struct SkeletonRow: View {
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6)
                .fill(.quaternary)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 7) {
                bar(span: 6)
                bar(span: 4)
                    .opacity(0.6)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private func bar(span: Int) -> some View {
        Capsule()
            .fill(.quaternary)
            .frame(height: 11)
            .containerRelativeFrame(.horizontal, count: 10, span: span, spacing: 0)
    }
}

// MARK: - Rows

private struct ArtistRow: View {
    let artist: Artist

    var body: some View {
        HStack(spacing: 12) {
            LibraryArtwork(artwork: artist.artwork, fallback: "music.microphone")
            Text(artist.name).lineLimit(1)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private struct AlbumRow: View {
    let album: Album

    var body: some View {
        HStack(spacing: 12) {
            LibraryArtwork(artwork: album.artwork, fallback: "square.stack")
            VStack(alignment: .leading, spacing: 2) {
                Text(album.title).lineLimit(1)
                Text(album.artistName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private struct PlaylistRow: View {
    let playlist: Playlist

    var body: some View {
        HStack(spacing: 12) {
            LibraryArtwork(artwork: playlist.artwork, fallback: "music.note.list")
            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name).lineLimit(1)
                if let curator = playlist.curatorName, !curator.isEmpty {
                    Text(curator)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private struct TrackRow: View {
    let track: Track

    var body: some View {
        HStack(spacing: 12) {
            LibraryArtwork(artwork: track.artwork, fallback: "music.note")
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).lineLimit(1)
                Text(track.isSong ? track.artistName : "Music video")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private struct LibraryArtwork: View {
    let artwork: Artwork?
    let fallback: String

    var body: some View {
        if let artwork {
            ArtworkImage(artwork, width: 48, height: 48)
                .clipShape(.rect(cornerRadius: 6))
        } else {
            RoundedRectangle(cornerRadius: 6)
                .fill(.quaternary)
                .frame(width: 48, height: 48)
                .overlay { Image(systemName: fallback).foregroundStyle(.secondary) }
        }
    }
}

private extension Track {
    var isSong: Bool {
        if case .song = self { return true }
        return false
    }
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
    .environment(\.saveTarget, .saved)
    .modelContainer(container)
}

private func albumsPreview(
    load: @escaping () async throws -> MusicItemCollection<Album>
) -> some View {
    NavigationStack {
        PagedLibraryList(
            title: "Albums",
            shelf: "albums",
            emptyTitle: "No albums yet",
            emptyMessage: "Albums you add to your library on this Apple ID show up here.",
            load: load
        ) { album in
            AlbumRow(album: album)
        }
    }
}

#Preview("Loading") {
    albumsPreview {
        try await Task.sleep(for: .seconds(600))
        return []
    }
}

#Preview("Empty") {
    albumsPreview { [] }
}

#Preview("Failed") {
    albumsPreview { throw URLError(.notConnectedToInternet) }
}
