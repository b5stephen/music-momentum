//
//  QuickResultsView.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit
import SwiftData
import SwiftUI

/// What drops down under the Mac's search field: with nothing typed, the way
/// back to the page last picked from, recent practice, recent listening and
/// the library's shelves;
/// as you type, a few of each kind of match, and Show All Results for the
/// rest on the full page.
struct QuickResultsView: View {
    let search: MacSongSearch

    @Query(sort: [
        SortDescriptor(\SavedSong.practicedAt, order: .reverse),
        SortDescriptor(\SavedSong.lastPracticed, order: .reverse),
    ])
    private var saved: [SavedSong]
    @State private var found = Found()
    @State private var recentlyPlayed: [Song] = []

    private struct Found {
        var term = ""
        var library: [Song] = []
        var catalog: [Song] = []
        var albums: [Album] = []
        var artists: [Artist] = []
        var isLoading = false
        var failed = false
    }

    private struct ResultGroup: Identifiable {
        let title: String?
        let rows: [QuickResult]
        var id: String { title ?? rows.first?.id ?? "" }
    }

    private var trimmed: String { search.term.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let groups = self.groups
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(groups) { group in
                            if let title = group.title {
                                Text(title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 10)
                                    .padding(.top, 8)
                                    .padding(.bottom, 2)
                            }
                            if group.rows.allSatisfy(\.isTile) {
                                HStack(spacing: 6) {
                                    ForEach(group.rows) { tile($0) }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                            } else {
                                ForEach(group.rows) { row($0) }
                            }
                        }
                        if groups.isEmpty { message }
                    }
                    .padding(6)
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: search.highlighted) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
            if !trimmed.isEmpty {
                Divider().padding(.horizontal, 8)
                row(.showAll)
                    .padding(6)
            }
        }
        .frame(width: 460)
        .frame(maxHeight: 560)
        .fixedSize(horizontal: false, vertical: true)
        .background(.regularMaterial, in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.12)) }
        .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
        .onChange(of: groups.flatMap(\.rows).map(\.id) + (trimmed.isEmpty ? [] : ["showAll"]), initial: true) { _, _ in
            search.items = groups.flatMap(\.rows) + (trimmed.isEmpty ? [] : [.showAll])
        }
        .task(id: trimmed) { await find(trimmed) }
        .task { await loadRecentlyPlayed() }
    }

    // MARK: - Groups

    private var groups: [ResultGroup] {
        if trimmed.isEmpty {
            var groups: [ResultGroup] = []
            if let place = search.resume { groups.append(ResultGroup(title: nil, rows: [.resume(place)])) }
            let recent = saved.prefix(3).map(QuickResult.saved)
            if !recent.isEmpty { groups.append(ResultGroup(title: "Practised Lately", rows: Array(recent))) }
            let played = recentlyPlayed.filter { song in !saved.contains { $0.matches(song) } }.prefix(3)
            if !played.isEmpty { groups.append(ResultGroup(title: "Played in Music", rows: played.map(QuickResult.song))) }
            groups.append(ResultGroup(title: "Your Library", rows: LibraryPage.shelves.map(QuickResult.shelf) + [.browse]))
            return groups
        }
        // Songs saved from these results stay where they were found.
        let matches = saved.filter {
            !search.wasSavedHere($0.songID)
                && ($0.title.localizedStandardContains(trimmed) || $0.artistName.localizedStandardContains(trimmed))
        }
        let isListed: (Song) -> Bool = { song in
            !search.wasSavedHere(song.id.rawValue) && matches.contains { $0.matches(song) }
        }
        let library = found.library.filter { !isListed($0) }
        let libraryCatalogIDs = Set(library.compactMap(\.catalogID))
        let catalog = found.catalog.filter { !isListed($0) && !libraryCatalogIDs.contains($0.id.rawValue) }
        return [
            ResultGroup(title: "Saved", rows: matches.prefix(3).map(QuickResult.saved)),
            ResultGroup(title: "Your Library", rows: library.prefix(3).map(QuickResult.song)),
            ResultGroup(title: "Apple Music", rows: catalog.prefix(4).map(QuickResult.song)),
            ResultGroup(title: "Albums", rows: found.albums.prefix(2).map(QuickResult.album)),
            ResultGroup(title: "Artists", rows: found.artists.prefix(2).map(QuickResult.artist)),
        ].filter { !$0.rows.isEmpty }
    }

    @ViewBuilder
    private var message: some View {
        Group {
            if found.isLoading || found.term != trimmed {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Searching\u{2026}")
                }
            } else if found.failed {
                Label("Couldn't search Apple Music", systemImage: "exclamationmark.triangle")
            } else {
                Text("No results for \u{201C}\(trimmed)\u{201D}")
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
    }

    // MARK: - Rows

    private func row(_ result: QuickResult) -> some View {
        QuickResultRow(result: result, isHighlighted: search.highlighted == result.id, term: trimmed)
            .id(result.id)
            .onHover { if $0 { search.highlight(result.id, byKey: false) } }
            .onTapGesture { search.open(result) }
    }

    private func tile(_ result: QuickResult) -> some View {
        QuickResultTile(result: result, isHighlighted: search.highlighted == result.id) { search.open(result) }
            .id(result.id)
            .onHover { if $0 { search.highlight(result.id, byKey: false) } }
    }

    // MARK: - Searching

    private func find(_ term: String) async {
        guard !term.isEmpty else {
            found = Found()
            return
        }
        found.isLoading = true
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }

        async let library: [Song]? = {
            var request = MusicLibrarySearchRequest(term: term, types: [Song.self])
            request.limit = 6
            return try? await Array(request.response().songs)
        }()
        async let catalog: MusicCatalogSearchResponse? = {
            var request = MusicCatalogSearchRequest(term: term, types: [Song.self, Album.self, Artist.self])
            request.limit = 6
            return try? await request.response()
        }()
        let (libraryResult, catalogResult) = await (library, catalog)
        // A cancelled request comes back as a connection error.
        guard !Task.isCancelled else { return }
        found = Found(
            term: term,
            library: libraryResult ?? [],
            catalog: catalogResult.map { Array($0.songs) } ?? [],
            albums: catalogResult.map { Array($0.albums) } ?? [],
            artists: catalogResult.map { Array($0.artists) } ?? [],
            failed: catalogResult == nil && libraryResult == nil
        )
    }

    /// Quietly empty when Apple Music can't be reached, as Browse's shelf is.
    private func loadRecentlyPlayed() async {
        var request = MusicRecentlyPlayedRequest<Song>()
        request.limit = 6
        if let songs = try? await request.response().items {
            recentlyPlayed = Array(songs)
        }
    }
}

/// A shelf of Your Library, or all of it, a click from the field.
private struct QuickResultTile: View {
    let result: QuickResult
    let isHighlighted: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(height: 18)
                Text(title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(.primary.opacity(isHighlighted ? 0.18 : 0.07), in: .rect(cornerRadius: 8))
            .contentShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    private var title: String {
        if case .shelf(let page) = result { page.title } else { "Browse All" }
    }

    private var systemImage: String {
        if case .shelf(let page) = result { page.systemImage } else { "square.grid.2x2" }
    }
}

/// One row: artwork, two lines, and on the highlighted song row its buttons.
private struct QuickResultRow: View {
    let result: QuickResult
    let isHighlighted: Bool
    let term: String

    var body: some View {
        HStack(spacing: 10) {
            artwork
                .frame(width: 30, height: 30)
                .clipShape(isArtist ? AnyShape(.circle) : AnyShape(.rect(cornerRadius: 4)))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .fontWeight(.medium)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .layoutPriority(-1)
            Spacer(minLength: 6)
            trailing
        }
        .padding(.horizontal, 8)
        .frame(height: 42)
        .background(.primary.opacity(isHighlighted ? 0.12 : 0), in: .rect(cornerRadius: 8))
        .contentShape(.rect)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isHighlighted ? [.isButton, .isSelected] : .isButton)
    }

    private var isArtist: Bool {
        if case .artist = result { true } else { false }
    }

    @ViewBuilder
    private var artwork: some View {
        switch result {
        case .saved(let saved):
            SavedSongArtwork(song: saved, side: 30)
        case .song(let song):
            cover(song.artwork)
        case .album(let album):
            cover(album.artwork)
        case .artist(let artist):
            cover(artist.artwork)
        case .resume(let place):
            if case .album(let album, _)? = place.path.last {
                cover(album.artwork)
            } else {
                glyph("arrow.uturn.backward")
            }
        case .shelf, .browse:
            EmptyView()
        case .showAll:
            glyph("magnifyingglass")
        }
    }

    @ViewBuilder
    private func cover(_ artwork: Artwork?) -> some View {
        if let artwork {
            ArtworkImage(artwork, width: 30, height: 30)
        } else {
            glyph("music.note")
        }
    }

    private func glyph(_ name: String) -> some View {
        Rectangle().fill(.quaternary)
            .overlay { Image(systemName: name).font(.system(size: 13, weight: .medium)) }
    }

    private var title: String {
        switch result {
        case .resume(let place): "Back to \(place.title)"
        case .saved(let saved): saved.title
        case .song(let song): song.title
        case .album(let album): album.title
        case .artist(let artist): artist.name
        case .shelf(let page): page.title
        case .browse: "Browse All"
        case .showAll: "Show All Results for \u{201C}\(term)\u{201D}"
        }
    }

    private var subtitle: String? {
        switch result {
        case .resume: "Where you left off"
        case .saved(let saved): saved.artistName
        case .song(let song):
            song.albumTitle.flatMap { $0.isEmpty ? nil : "\(song.artistName) \u{2014} \($0)" } ?? song.artistName
        case .album(let album): "Album \u{00B7} \(album.artistName)"
        case .artist: "Artist"
        case .shelf, .browse, .showAll: nil
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch result {
        case .saved(let saved):
            if isHighlighted {
                SongQuickActions(saved: saved, showsKeys: true) {
                    try? await SongLookup.song(saved: saved)
                }
            } else {
                Text("\(saved.percent)%")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.tint)
            }
        case .song(let song):
            if isHighlighted {
                SongQuickActions(song: song, showsKeys: true)
            } else {
                SavedSpeed(song: song)
                if let duration = song.duration { PlayLengthText(seconds: duration) }
            }
        case .shelf, .browse:
            EmptyView()
        case .album, .artist, .resume:
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        case .showAll:
            Text("\u{2318}\u{21A9}")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
// MARK: - Previews

@MainActor
private func quickPreview(term: String = "", closedResults: String? = nil, highlighted: String? = nil) -> some View {
    let container = try! AppSchema.inMemoryContainer()
    let context = container.mainContext
    SavedSong.save(songID: "1", title: "Harbour Lights", artistName: "Mara Ellis", artworkData: nil, speed: 0.75, in: context)
    SavedSong.save(songID: "2", title: "Blue in Green", artistName: "Miles Davis", artworkData: nil, speed: 0.55, in: context)
    SavedSong.save(songID: "3", title: "Blue Bossa", artistName: "Joe Henderson", artworkData: nil, speed: 0.8, in: context)
    let search = MacSongSearch()
    if let closedResults {
        search.term = closedResults
        search.showPage()
        search.close()
    }
    search.term = term
    if let highlighted { search.highlight(highlighted) }
    return QuickResultsView(search: search)
        .macSearchPicking(search)
        .padding(30)
        .modelContainer(container)
}

#Preview("Nothing typed", traits: .fixedLayout(width: 540, height: 420)) {
    quickPreview(highlighted: "2")
}

#Preview("Back to results", traits: .fixedLayout(width: 540, height: 420)) {
    quickPreview(closedResults: "blue")
}

#Preview("Library tile", traits: .fixedLayout(width: 540, height: 460)) {
    quickPreview(closedResults: "blue", highlighted: "shelf-Playlists")
}

#Preview("Typing", traits: .fixedLayout(width: 540, height: 360)) {
    quickPreview(term: "blue", highlighted: "3")
}
#endif
