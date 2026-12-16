//
//  ListsView.swift
//  MusicMomentum
//
//  Created by Stephen Denekamp on 26/11/2026.
//

#if os(macOS)
import MusicKit
import SwiftData
import SwiftUI

/// The Mac main window's Lists mode: saved songs as a table by list, for
/// organising in bulk and for a teacher switching songs mid-lesson, with the
/// player bar under the table. Loading a song here leaves it paused.
struct ListsView: View {
    let controller: PlaybackController
    /// Stands in for a loaded song; see `SampleSong`.
    var sampleTrack: PracticeView.Track?
    @Binding var playerExpanded: Bool

    @Environment(\.modelContext) private var modelContext
    @Environment(\.showMainWindowMode) private var showMode
    @Environment(\.macSongSearch) private var search
    @Query(sort: \SavedSong.lastPracticed, order: .reverse)
    private var allSongs: [SavedSong]
    @Query(sort: [SortDescriptor(\PracticeList.sortOrder), SortDescriptor(\PracticeList.createdAt)])
    private var lists: [PracticeList]

    private enum SidebarItem: Hashable {
        case all
        case unfiled
        case practiced
        case list(String)
    }

    private struct TableSong: Identifiable {
        let id: PersistentIdentifier
        let song: SavedSong
        let titleKey: String
        let artist: String
        let speed: Double
        let markerCount: Int
        let practicedAt: Date
    }

    private struct RowSection: Identifiable {
        let id: String
        let title: String?
        var rows: [TableSong]
    }

    /// Held in state rather than built in a binding's getter: a fresh `id` on
    /// every redraw made the sheet re-present and drop its unsaved ticks.
    private struct SongSelectionBatch: Identifiable {
        let id = UUID()
        let songs: [SavedSong]
    }

    nonisolated private struct TableSort: SortComparator, Hashable, Sendable {
        enum Field: Hashable, Sendable {
            case title, speed, markers, practiced
        }

        var field: Field
        var order: SortOrder = .forward

        func compare(_ lhs: TableSong, _ rhs: TableSong) -> ComparisonResult {
            let base: ComparisonResult
            switch field {
            case .title:
                base = lhs.titleKey.localizedStandardCompare(rhs.titleKey)
            case .speed:
                base = lhs.speed < rhs.speed ? .orderedAscending : (lhs.speed > rhs.speed ? .orderedDescending : .orderedSame)
            case .markers:
                base = lhs.markerCount < rhs.markerCount ? .orderedAscending : (lhs.markerCount > rhs.markerCount ? .orderedDescending : .orderedSame)
            case .practiced:
                base = lhs.practicedAt < rhs.practicedAt ? .orderedAscending : (lhs.practicedAt > rhs.practicedAt ? .orderedDescending : .orderedSame)
            }
            guard order == .reverse else { return base }
            return switch base {
            case .orderedAscending: .orderedDescending
            case .orderedDescending: .orderedAscending
            case .orderedSame: .orderedSame
            }
        }
    }

    @State private var sidebarItem: SidebarItem?
    @State private var extraFilterIDs = Set<String>()
    @State private var matchMode: ListFilter.MatchMode = .all
    @State private var selection = Set<PersistentIdentifier>()
    /// The room the table leaves under itself for the bar, which floats over
    /// it. Resizing the table while the bar animated made its rows flash, so
    /// it grows only once the bar has risen over it, and shrinks at once,
    /// under a bar still on its way down.
    @State private var playerInset: CGFloat = 0
    @State private var growInset: Task<Void, Never>?
    /// The song cell under the pointer, whose artwork offers play. Only the
    /// Song column: a `Table` row has no hover, and its other cells' hover
    /// came and went unreliably (the Speed button's cell never reported it),
    /// so a row pieced together from them stuck on or never lit.
    @State private var hoveredRow: PersistentIdentifier?
    @State private var hoveredSidebarItem: SidebarItem?
    init(
        controller: PlaybackController,
        sampleTrack: PracticeView.Track? = nil,
        playerExpanded: Binding<Bool>,
        opensRecentlyPracticed: Bool = false
    ) {
        self.controller = controller
        self.sampleTrack = sampleTrack
        _playerExpanded = playerExpanded
        _sidebarItem = State(initialValue: opensRecentlyPracticed ? .practiced : .all)
    }

    @State private var librarySort = [TableSort(field: .title)]
    /// Recently Practiced keeps its own sort, reset to newest first on every
    /// visit, so a column clicked there doesn't carry over to the others.
    @State private var practicedSort = Self.newestFirst
    private static let newestFirst = [TableSort(field: .practiced, order: .reverse)]
    @State private var listPrompt: ListPrompt?
    @State private var assigning: SongSelectionBatch?
    @State private var addingSongsToList: PracticeList?
    @State private var speedEditingSong: SavedSong?
    @State private var listPopoverSong: SavedSong?
    @State private var lookupError: String?
    @State private var loadingID: String?
    /// Only vertical: the sidebar adds its own margin either side of a row
    /// whose insets are cleared, and 10pt here set the lists in from the
    /// Library rows.
    private static let listRowPadding = EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)

    private var activeList: PracticeList? {
        guard case let .list(id) = sidebarItem else { return nil }
        return lists.first { $0.listID == id }
    }

    private var unfiledCount: Int {
        allSongs.filter(\.isUnfiled).count
    }

    private var practicedCount: Int {
        recentlyPracticed.count
    }

    private var recentlyPracticed: [SavedSong] {
        let cutoff = SongSection.recentCutoff(now: .now, calendar: .current)
        return allSongs.filter { ($0.practicedAt ?? .distantPast) >= cutoff }
    }

    private var tableSort: Binding<[TableSort]> {
        sidebarItem == .practiced ? $practicedSort : $librarySort
    }

    /// Date headings only make sense while the rows run in date order.
    private var groupsByDate: Bool {
        sidebarItem == .practiced && practicedSort.first?.field == .practiced
    }

    private var rowSections: [RowSection] {
        let rows = sortedRows
        guard groupsByDate else { return [RowSection(id: "all", title: nil, rows: rows)] }
        let now = Date.now
        var sections: [RowSection] = []
        for row in rows {
            let heading = SongSection.dateHeading(for: row.practicedAt, now: now, calendar: .current)
            if sections.last?.id == heading.id {
                sections[sections.count - 1].rows.append(row)
            } else {
                sections.append(RowSection(id: heading.id, title: heading.title, rows: [row]))
            }
        }
        return sections
    }

    private var displayedSongs: [SavedSong] {
        let base: [SavedSong]
        switch sidebarItem ?? .all {
        case .all:
            base = extraFilterIDs.isEmpty
                ? allSongs
                : ListFilter.lists(ids: extraFilterIDs, match: matchMode).apply(to: allSongs)
        case .unfiled:
            base = allSongs.filter(\.isUnfiled)
        case .practiced:
            base = recentlyPracticed
        case let .list(id):
            var ids: Set<String> = [id]
            ids.formUnion(extraFilterIDs)
            base = ListFilter.lists(ids: ids, match: matchMode).apply(to: allSongs)
        }
        return base
    }

    private var sortedRows: [TableSong] {
        displayedSongs.map { song in
            TableSong(
                id: song.persistentModelID,
                song: song,
                titleKey: String(SongSection.sortingName(song.title)),
                artist: String(SongSection.sortingName(song.artistName)),
                speed: song.speed,
                markerCount: (song.markers ?? []).count,
                practicedAt: song.practicedAt ?? .distantPast
            )
        }
        .sorted(using: tableSort.wrappedValue)
    }

    private var selectedSongs: [SavedSong] {
        displayedSongs.filter { selection.contains($0.persistentModelID) }
    }

    var body: some View {
        splitView
            .navigationTitle(detailTitle)
            .toolbar { toolbarContent }
            .focusedSceneValue(\.newListAction, NewListAction { listPrompt = .create() })
            .listPrompts($listPrompt) { newList, hadInitialSongs in
                if !hadInitialSongs {
                    // The search page covers the table the list would show in.
                    if let search, search.showsPage { search.close() }
                    sidebarItem = .list(newList.listID)
                }
            }
            .sheet(item: $addingSongsToList) { list in
                AddSongsToListSheet(list: list)
            }
            .sheet(item: $assigning) { batch in
                AssignListsSheet(songs: batch.songs)
                    .frame(minWidth: 360, minHeight: 380)
            }
            .alert("Couldn't open that song", isPresented: lookupAlertBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(lookupError ?? "")
            }
            .onChange(of: lists) { _, updated in
                let validIDs = Set(updated.map(\.listID))
                extraFilterIDs.formIntersection(validIDs)
                if case let .list(id) = sidebarItem, !validIDs.contains(id) {
                    sidebarItem = .all
                }
            }
            .onChange(of: activeList, initial: true) { _, list in search?.listTarget = list }
            .onChange(of: sidebarItem) { _, item in
                selection.removeAll()
                if item == .practiced { practicedSort = Self.newestFirst }
            }
    }

    private var splitView: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 280)
        } detail: {
            Group {
                if let search, search.showsPage {
                    MacSearchPage(search: search)
                } else {
                    detail
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: playerInset)
            }
            .overlay(alignment: .bottom) {
                PlayerBar(
                    controller: controller, sampleTrack: sampleTrack, isExpanded: $playerExpanded
                )
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { reservePlayerRoom($0) }
            }
        }
    }

    private func reservePlayerRoom(_ height: CGFloat) {
        growInset?.cancel()
        func set() {
            var unanimated = Transaction()
            unanimated.disablesAnimations = true
            withTransaction(unanimated) { playerInset = height }
        }
        guard height > playerInset, playerInset > 0 else { return set() }
        growInset = Task {
            try? await Task.sleep(for: .milliseconds(450))
            if !Task.isCancelled { set() }
        }
    }

    private var lookupAlertBinding: Binding<Bool> {
        Binding(
            get: { lookupError != nil },
            set: { if !$0 { lookupError = nil } }
        )
    }

    // MARK: - Sidebar

    /// Nothing is selected while the search page covers the table: a click on
    /// the selected row changes nothing, so the list last open couldn't be
    /// gone back to from here.
    private var sidebarSelection: Binding<SidebarItem?> {
        Binding(
            get: { search?.showsPage == true ? nil : sidebarItem },
            set: { item in
                if let search, search.showsPage {
                    guard item != nil else { return }
                    search.close()
                }
                sidebarItem = item
            }
        )
    }

    private var sidebar: some View {
        List(selection: sidebarSelection) {
            Section("Library") {
                sidebarRow(
                    "All Songs", icon: "bookmark", count: allSongs.count, item: .all,
                    add: .init(help: "Add a song from Apple Music", isEnabled: controller.canUseMusic) { addSong() }
                )
                .tag(SidebarItem.all)
                sidebarRow("Not in a List", icon: "tray", count: unfiledCount)
                    .tag(SidebarItem.unfiled)
                sidebarRow("Recently Practised", icon: "clock", count: practicedCount)
                    .tag(SidebarItem.practiced)
            }

            Section("Lists") {
                ForEach(lists) { list in
                    // The row's insets sat outside the drop target, so the
                    // drop highlight only came on with the pointer over the
                    // label. The insets move inside the row's content instead.
                    sidebarRow(
                        list.name, icon: "folder", count: list.songCount, item: .list(list.listID),
                        add: .init(help: "Add Songs to \u{201C}\(list.name)\u{201D}", list: list)
                    )
                        .padding(Self.listRowPadding)
                        .contentShape(.rect)
                        .tag(SidebarItem.list(list.listID))
                        .contextMenu {
                            addChoices(for: list)
                            Divider()
                            Button { listPrompt = .rename(list) } label: {
                                Label("Rename\u{2026}", systemImage: "pencil")
                            }
                            Divider()
                            Button(role: .destructive) { listPrompt = .delete(list) } label: {
                                Label("Delete List", systemImage: "trash")
                            }
                        }
                        .dropDestination(for: String.self) { items, _ in
                            assignDraggedIDs(items, to: list)
                        }
                        .listRowInsets(EdgeInsets())
                }
                .onMove { source, destination in
                    var reordered = lists
                    reordered.move(fromOffsets: source, toOffset: destination)
                    PracticeList.reorder(reordered, in: modelContext)
                }

                Button {
                    listPrompt = .create()
                } label: {
                    Label("New List\u{2026}", systemImage: "plus")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.sidebar)
    }

    private struct SidebarAdd {
        let help: String
        var isEnabled = true
        /// The list whose + offers both places to add from.
        var list: PracticeList?
        var action: () -> Void = {}
    }

    /// Ticking saved songs and finding new ones are different jobs: a sheet
    /// is quickest for the first, the full page has the room for the second.
    @ViewBuilder
    private func addChoices(for list: PracticeList) -> some View {
        Button("Add from Saved\u{2026}", systemImage: "bookmark") { addingSongsToList = list }
            .disabled(allSongs.isEmpty)
        Button("Add from Apple Music\u{2026}", systemImage: "music.note") { browse(addingTo: list) }
            .disabled(!controller.canUseMusic)
    }

    /// The + takes the count's place under the pointer, as Mail's sidebar
    /// swaps a badge for its controls. Shown beside the count it crowded it,
    /// and shown on the selected row as well it hid that list's count for as
    /// long as it was open.
    private func sidebarRow(
        _ title: String, icon: String, count: Int, item: SidebarItem? = nil, add: SidebarAdd? = nil
    ) -> some View {
        let showsAdd = add?.isEnabled == true && item != nil && hoveredSidebarItem == item
        return HStack {
            Label(title, systemImage: icon)
                .lineLimit(1)
            Spacer()
            // Centred on the count rather than sharing its trailing edge: the
            // glyph is wider than a digit, so trailing-aligned it seemed to
            // appear left of the number it replaced.
            Text("\(count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .opacity(showsAdd ? 0 : 1)
                .overlay {
                    if let add {
                        Group {
                            if let list = add.list {
                                Menu { addChoices(for: list) } label: { addGlyph }
                                    .menuStyle(.button)
                                    .menuIndicator(.hidden)
                            } else {
                                Button(action: add.action) { addGlyph }
                            }
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                        .foregroundStyle(.secondary)
                        .opacity(showsAdd ? 1 : 0)
                        .allowsHitTesting(showsAdd)
                        .help(add.help)
                        .accessibilityHidden(true)
                    }
                }
        }
        .contentShape(.rect)
        .onHover { inside in
            guard let item else { return }
            if inside {
                hoveredSidebarItem = item
            } else if hoveredSidebarItem == item {
                hoveredSidebarItem = nil
            }
        }
        .accessibilityActions {
            if let add, add.isEnabled {
                if let list = add.list {
                    addChoices(for: list)
                } else {
                    Button(add.help, action: add.action)
                }
            }
        }
    }

    private var addGlyph: some View {
        Image(systemName: "plus.circle.fill")
            .font(.body)
            .fixedSize()
            .contentShape(.circle)
    }

    // MARK: - Detail

    @ViewBuilder
    private var detail: some View {
        VStack(spacing: 0) {
            if !extraFilterIDs.isEmpty {
                combinedFilterStrip
            }

            if allSongs.isEmpty {
                ContentUnavailableView {
                    Label("No saved songs yet", systemImage: "bookmark")
                } description: {
                    Text("Save a song to adjust its speed, add markers, and organize it into lists.")
                } actions: {
                    Button("Add Song") { addSong() }
                        .buttonStyle(CallToActionButtonStyle())
                        .disabled(!controller.canUseMusic)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if displayedSongs.isEmpty {
                emptyFilterState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(selection: $selection, sortOrder: tableSort) {
                    TableColumn("Song", sortUsing: TableSort(field: .title)) { item in
                        songCell(item.song)
                            .songHover(item.id, $hoveredRow)
                    }
                    .width(min: 220, ideal: 290)

                    TableColumn("Lists") { item in
                        listsCell(item.song)
                    }
                    .width(min: 180, ideal: 260)

                    TableColumn("Speed", sortUsing: TableSort(field: .speed)) { item in
                        speedCell(item.song)
                    }
                    .width(min: 70, ideal: 80)

                    TableColumn("Markers", sortUsing: TableSort(field: .markers)) { item in
                        Text(markerSummary(for: item.song))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .width(min: 95, ideal: 120)

                    TableColumn("Last Practised", sortUsing: TableSort(field: .practiced)) { item in
                        practicedCell(item.song)
                    }
                    .width(min: 105, ideal: 130)
                } rows: {
                    ForEach(rowSections) { section in
                        if let title = section.title {
                            Section(title) {
                                ForEach(section.rows) { item in
                                    TableRow(item)
                                        .draggable(dragPayload(for: item))
                                }
                            }
                        } else {
                            ForEach(section.rows) { item in
                                TableRow(item)
                                    .draggable(dragPayload(for: item))
                            }
                        }
                    }
                }
                // The table's own primary action, so a double-click anywhere
                // on a row opens it; a tap gesture on the song cell only
                // caught clicks on the title and artwork.
                .contextMenu(forSelectionType: PersistentIdentifier.self) { ids in
                    if ids.count == 1, let song = song(for: ids.first) {
                        rowContextMenu(for: song)
                    }
                } primaryAction: { ids in
                    if ids.count == 1, let song = song(for: ids.first) {
                        load(song)
                    }
                }
                .onKeyPress(.return) {
                    guard selectedSongs.count == 1, let song = selectedSongs.first else { return .ignored }
                    load(song)
                    return .handled
                }
            }

            if !selection.isEmpty {
                bulkBar
            }
        }
    }

    private var combinedFilterStrip: some View {
        HStack(spacing: 8) {
            Text("Filtered by:")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(lists.filter { extraFilterIDs.contains($0.listID) }) { list in
                Button {
                    extraFilterIDs.remove(list.listID)
                } label: {
                    HStack(spacing: 4) {
                        Text(list.name)
                            .font(.caption.weight(.medium))
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(Color.accentText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.14), in: .capsule)
                }
                .buttonStyle(.plain)
            }
            if extraFilterIDs.count > 1 || activeList != nil {
                Picker("Match", selection: $matchMode) {
                    Text("Match All").tag(ListFilter.MatchMode.all)
                    Text("Match Any").tag(ListFilter.MatchMode.any)
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            Spacer()
            Button("Clear") { extraFilterIDs.removeAll() }
                .buttonStyle(.link)
                .font(.caption)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder
    private var emptyFilterState: some View {
        if let list = activeList {
            ContentUnavailableView {
                Label("No songs in \(list.name)", systemImage: "folder")
            } description: {
                Text("Drag songs onto \u{201C}\(list.name)\u{201D} in the sidebar, or add some here.")
            } actions: {
                Button("Add from Saved\u{2026}") { addingSongsToList = list }
                    .buttonStyle(CallToActionButtonStyle())
                Button("Add from Apple Music\u{2026}") { browse(addingTo: list) }
                    .buttonStyle(CallToActionButtonStyle())
                    .disabled(!controller.canUseMusic)
            }
        } else {
            ContentUnavailableView("No matching songs", systemImage: "line.3.horizontal.decrease.circle")
        }
    }

    private func songCell(_ song: SavedSong) -> some View {
        HStack(spacing: 10) {
            SavedSongArtwork(song: song, side: 32, isLoading: loadingID == song.songID)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(song.title)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    if isLoaded(song) {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(song.artistName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            playButton(song, isShown: hoveredRow == song.persistentModelID && loadingID != song.songID)
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
    }

    private func playButton(_ song: SavedSong, isShown: Bool) -> some View {
        RowPlayButton(
            title: song.title,
            pauses: isLoaded(song) && controller.isPlaying,
            isShown: isShown
        ) { play(song) }
    }

    private func listsCell(_ song: SavedSong) -> some View {
        HStack(spacing: 6) {
            ForEach(song.lists.prefix(3)) { list in
                HStack(spacing: 4) {
                    Text(list.name)
                        .font(.caption)
                        .lineLimit(1)
                    Button {
                        PracticeList.remove([song], from: list, in: modelContext)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .opacity(0.6)
                    }
                    .buttonStyle(.plain)
                    .help("Remove from \(list.name)")
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(.quaternary, in: .capsule)
            }

            if song.lists.count > 3 {
                Text("+\(song.lists.count - 3)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Button {
                listPopoverSong = song
            } label: {
                Image(systemName: "plus.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Assign lists")
            .popover(isPresented: Binding(
                get: { listPopoverSong?.persistentModelID == song.persistentModelID },
                set: { if !$0 { listPopoverSong = nil } }
            )) {
                ListMembershipPopover(song: song, lists: lists) {
                    listPopoverSong = nil
                    listPrompt = .create(addingSongs: [song])
                }
            }
        }
    }

    private func speedCell(_ song: SavedSong) -> some View {
        Button {
            speedEditingSong = song
        } label: {
            Text("\(song.percent)%")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .popover(isPresented: Binding(
            get: { speedEditingSong?.persistentModelID == song.persistentModelID },
            set: { if !$0 { speedEditingSong = nil } }
        )) {
            SpeedPopover(song: song) { newSpeed in
                save(speed: newSpeed, for: song)
            }
        }
    }

    private func practicedCell(_ song: SavedSong) -> some View {
        Group {
            if let date = song.practicedAt {
                Text(date, style: .relative)
            } else {
                Text("Never")
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }

    private var bulkBar: some View {
        HStack(spacing: 12) {
            Text("\(selectedSongs.count) selected")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)

            Spacer()

            Button("Add to Lists\u{2026}") {
                assigning = SongSelectionBatch(songs: selectedSongs)
            }

            if let list = activeList {
                Button("Remove from \u{201C}\(list.name)\u{201D}") {
                    PracticeList.remove(selectedSongs, from: list, in: modelContext)
                    selection.removeAll()
                }
            }

            Menu("Set Speed") {
                ForEach(SpeedInput.menuSpeeds, id: \.self) { percent in
                    Button("\(percent)%") {
                        let rate = Double(percent) / 100
                        for song in selectedSongs { save(speed: rate, for: song) }
                    }
                }
            }

            Button("Delete", role: .destructive) {
                for song in selectedSongs { controller.delete(song, in: modelContext) }
                selection.removeAll()
            }

            Button("Clear") { selection.removeAll() }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        // They act on the table, so they go while the search page covers it,
        // and keep a capsule of their own: joined to the search field, they
        // read as filtering and adding to its results.
        if search?.showsPage != true {
            ToolbarItem(placement: .primaryAction) {
                // A bare list of names gave no hint that picking one filters
                // the table, so the menu says what it does, and the picks show
                // as removable tags under the toolbar.
                Menu {
                    if lists.isEmpty {
                        Text("No lists yet")
                    } else {
                        Section(activeList == nil ? "Show songs in" : "Also filter by") {
                            ForEach(lists.filter { $0.listID != activeList?.listID }) { list in
                                Toggle(list.name, isOn: Binding(
                                    get: { extraFilterIDs.contains(list.listID) },
                                    set: { isOn in
                                        if isOn {
                                            extraFilterIDs.insert(list.listID)
                                        } else {
                                            extraFilterIDs.remove(list.listID)
                                        }
                                    }
                                ))
                            }
                        }
                        if extraFilterIDs.count > 1 || (activeList != nil && !extraFilterIDs.isEmpty) {
                            Picker("Match", selection: $matchMode) {
                                ForEach(ListFilter.MatchMode.allCases) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            }
                            .pickerStyle(.inline)
                        }
                        if !extraFilterIDs.isEmpty {
                            Divider()
                            Button("Clear Filters") { extraFilterIDs.removeAll() }
                        }
                    }
                } label: {
                    // Coral while a filter is on, per "coral means on".
                    Image(systemName: "line.3.horizontal.decrease")
                        .foregroundStyle(extraFilterIDs.isEmpty ? Color.secondary : Color.accentColor)
                }
                .menuIndicator(.hidden)
                .accessibilityLabel("Filter by List")
                .help(extraFilterIDs.isEmpty
                    ? "Filter by list: show only songs in the lists you pick"
                    : "Filtered by \(extraFilterIDs.count) \(extraFilterIDs.count == 1 ? "list" : "lists")")
            }
            if let list = activeList {
                ToolbarItem(placement: .primaryAction) {
                    Menu { addChoices(for: list) } label: {
                        Label("Add Songs", systemImage: "plus")
                    }
                    .menuIndicator(.hidden)
                    .help("Add Songs to \u{201C}\(list.name)\u{201D}")
                }
            }
        }
        if let search { MacSearchToolbarItem(search: search) }
    }

    @ViewBuilder
    private func rowContextMenu(for song: SavedSong) -> some View {
        Button { play(song) } label: {
            isLoaded(song) && controller.isPlaying
                ? Label("Pause", systemImage: "pause")
                : Label("Play", systemImage: "play")
        }
        Button { load(song) } label: { Label("Load", systemImage: "music.note") }
        Button {
            load(song)
            showMode(.practice)
        } label: { Label("Open in Practice", systemImage: "guitars") }
        SavedListMenu(song: song, lists: lists) {
            listPrompt = .create(addingSongs: [song])
        }
        if let list = activeList {
            Button {
                PracticeList.remove([song], from: list, in: modelContext)
            } label: {
                Label("Remove from \u{201C}\(list.name)\u{201D}", systemImage: "minus.circle")
            }
        }
        Divider()
        Button("Delete", role: .destructive) { controller.delete(song, in: modelContext) }
    }

    private var detailTitle: String {
        switch sidebarItem ?? .all {
        case .all: "All Saved Songs"
        case .unfiled: "Not in a List"
        case .practiced: "Recently Practised"
        case let .list(id): lists.first { $0.listID == id }?.name ?? "Saved Songs"
        }
    }

    // MARK: - Helpers

    private func markerSummary(for song: SavedSong) -> String {
        let markers = song.markers ?? []
        let loops = markers.filter(\.isClip).count
        let points = markers.count - loops
        switch (loops, points) {
        case (0, 0): return "\u{2014}"
        case let (l, 0): return l == 1 ? "1 loop" : "\(l) loops"
        case let (0, p): return p == 1 ? "1 marker" : "\(p) markers"
        case let (l, p): return "\(l)L \u{00B7} \(p)M"
        }
    }

    private func song(for id: PersistentIdentifier?) -> SavedSong? {
        guard let id else { return nil }
        return allSongs.first { $0.persistentModelID == id }
    }

    private func isLoaded(_ song: SavedSong) -> Bool {
        if let selected = controller.selectedSong { return song.matches(selected) && allSongs.best(for: selected) === song }
        return sampleTrack?.id == song.songID
    }

    private func dragPayload(for item: TableSong) -> String {
        if selection.contains(item.id) {
            return selectedSongs.map(\.songID).joined(separator: "\n")
        }
        return item.song.songID
    }

    private func assignDraggedIDs(_ payloads: [String], to list: PracticeList) {
        let ids = Set(payloads.flatMap { $0.split(separator: "\n").map(String.init) })
        let songs = allSongs.filter { ids.contains($0.songID) }
        guard !songs.isEmpty else { return }
        PracticeList.add(songs, to: list, in: modelContext)
    }

    /// The library in place of the table, its rows offering to add to `list`.
    private func browse(addingTo list: PracticeList) {
        Task {
            guard await controller.requestAuthorizationIfNeeded(), let search else { return }
            sidebarItem = .list(list.listID)
            // Results already showing are what's being added from.
            if !search.showsPage { search.showPage() }
        }
    }

    private func addSong() {
        search?.focus()
    }

    private func save(speed: Double, for song: SavedSong) {
        song.speed = speed
        SavedSong.touch(song, in: modelContext)
        if controller.selectedSong != nil, isLoaded(song) {
            controller.playbackRate = speed
        }
    }

    private func play(_ song: SavedSong) {
        if isLoaded(song), controller.selectedSong != nil {
            controller.togglePlayPause()
        } else {
            load(song, andPlay: true)
        }
    }

    private func load(_ song: SavedSong, andPlay: Bool = false) {
        loadingID = song.songID
        Task {
            // A newer pick's row owns the spinner by now.
            defer { if loadingID == song.songID { loadingID = nil } }
            guard await controller.requestAuthorizationIfNeeded() else {
                lookupError = "Allow Apple Music access in System Settings to practise this song."
                return
            }
            do {
                _ = andPlay
                    ? try await controller.play(saved: song)
                    : try await controller.select(saved: song)
            } catch {
                lookupError = error is SongGoneError
                    ? error.localizedDescription
                    : "Couldn't find that song: \(error.localizedDescription)"
            }
        }
    }
}

private struct ListMembershipPopover: View {
    let song: SavedSong
    let lists: [PracticeList]
    let onNewList: () -> Void

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Lists")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if lists.isEmpty {
                Text("No lists yet")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(lists) { list in
                    let included = song.isInList(list)
                    Button {
                        if included {
                            PracticeList.remove([song], from: list, in: modelContext)
                        } else {
                            PracticeList.add([song], to: list, in: modelContext)
                        }
                    } label: {
                        HStack {
                            Image(systemName: included ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(included ? Color.accentText : Color.secondary)
                            Text(list.name)
                            Spacer()
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            Divider()
            Button {
                onNewList()
            } label: {
                Label("New List\u{2026}", systemImage: "plus")
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .frame(minWidth: 180)
    }
}

/// The song's saved speed on Practice's knob, as a draft: nothing is stored,
/// or played, until Save.
private struct SpeedPopover: View {
    let song: SavedSong
    let onCommit: (Double) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var speed: Double
    @State private var isTyping = false

    init(song: SavedSong, onCommit: @escaping (Double) -> Void) {
        self.song = song
        self.onCommit = onCommit
        _speed = State(initialValue: song.speed)
    }

    var body: some View {
        VStack(spacing: 12) {
            SpeedWheelPicker(
                speed: $speed,
                savedSpeed: song.speed,
                diameter: 200,
                onTypingChanged: { isTyping = $0 }
            )

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(isTyping ? nil : .cancelAction)
                Spacer()
                Button("Save") {
                    onCommit(speed)
                    dismiss()
                }
                .keyboardShortcut(isTyping ? nil : .defaultAction)
            }
        }
        .padding(14)
        .frame(width: 228)
    }
}

// MARK: - Previews

#Preview("Lists", traits: .fixedLayout(width: 980, height: 640)) {
    let container = try! AppSchema.inMemoryContainer()
    let context = container.mainContext
    let s1 = SavedSong.save(songID: "1", title: "Blackbird", artistName: "The Beatles", artworkData: nil, speed: 0.75, in: context)
    let s2 = SavedSong.save(songID: "2", title: "Little Wing", artistName: "Jimi Hendrix", artworkData: nil, speed: 0.6, in: context)
    SavedSong.save(songID: "3", title: "Autumn Leaves", artistName: "Miles Davis", artworkData: nil, speed: 0.85, in: context)
    SongMarker.add(to: s2, name: "Intro", startTime: 0, endTime: 22, in: context)
    let acoustic = PracticeList.create(name: "Acoustic", in: context)
    let level2 = PracticeList.create(name: "Level 2", in: context)
    PracticeList.add([s1], to: acoustic, in: context)
    PracticeList.add([s1, s2], to: level2, in: context)

    return ListsView(
        controller: PlaybackController(),
        sampleTrack: .init(
            id: "2", title: "Little Wing", artistName: "Jimi Hendrix",
            palette: ArtworkPalette(cover: OKLCH(red: 0.43, green: 0.16, blue: 0.37))
        ),
        playerExpanded: .constant(false)
    )
        .modelContainer(container)
}

#Preview("Speed popover") {
    let container = try! AppSchema.inMemoryContainer()
    let song = SavedSong.save(songID: "1", title: "Blackbird", artistName: "The Beatles", artworkData: nil, speed: 0.75, in: container.mainContext)
    return SpeedPopover(song: song) { _ in }
        .modelContainer(container)
}

#Preview("Recently Practised", traits: .fixedLayout(width: 980, height: 640)) {
    let container = try! AppSchema.inMemoryContainer()
    let context = container.mainContext
    let played: [(String, String, Double)] = [
        ("Blackbird", "The Beatles", 0.1), ("Little Wing", "Jimi Hendrix", 0.3),
        ("Autumn Leaves", "Miles Davis", 1.2), ("Imagine", "John Lennon", 4),
        ("Everybody Hurts", "R.E.M.", 12), ("Wonderwall", "Oasis", 45),
    ]
    for (index, (title, artist, daysAgo)) in played.enumerated() {
        let song = SavedSong.save(songID: "\(index)", title: title, artistName: artist, artworkData: nil, speed: 0.7, in: context)
        song.practicedAt = .now.addingTimeInterval(-daysAgo * 86_400)
    }

    return ListsView(controller: PlaybackController(), playerExpanded: .constant(false), opensRecentlyPracticed: true)
        .modelContainer(container)
}

#Preview("Empty library", traits: .fixedLayout(width: 980, height: 640)) {
    ListsView(controller: PlaybackController(), playerExpanded: .constant(false))
        .modelContainer(try! AppSchema.inMemoryContainer())
}
/// At the Song column's trailing end of the row under the pointer: plays
/// as well as loads, unlike a double-click, and on the song already playing
/// pauses. A coral tint, not a fill, since solid coral is for looping; white
/// on a selected row, whose fill is coral. Darkening the artwork under a
/// glyph, as Music does, made the column flicker as the pointer crossed it.
/// Always laid out and faded, so the title truncates the same either way.
private struct RowPlayButton: View {
    let title: String
    let pauses: Bool
    let isShown: Bool
    let action: () -> Void

    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        let onSelection = prominence == .increased
        Button(action: action) {
            Image(systemName: pauses ? "pause.fill" : "play.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(onSelection ? Color.white : Color.accentText)
                .frame(width: 26, height: 26)
                .background(onSelection ? AnyShapeStyle(.white.opacity(0.22)) : AnyShapeStyle(.tint.opacity(0.14)), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(isShown)
        .animation(.easeOut(duration: isShown ? 0.15 : 0.1), value: isShown)
        .help(pauses ? "Pause" : "Play")
        .accessibilityHidden(!isShown)
        .accessibilityLabel(pauses ? "Pause \(title)" : "Play \(title)")
    }
}

private extension View {
    func songHover(_ row: PersistentIdentifier, _ hovered: Binding<PersistentIdentifier?>) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .onHover { inside in
                if inside {
                    hovered.wrappedValue = row
                } else if hovered.wrappedValue == row {
                    hovered.wrappedValue = nil
                }
            }
    }
}
#endif
