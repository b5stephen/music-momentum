//
//  PagedLibraryList.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// Loads a `MusicItemCollection` a batch at a time, and owns the loading,
/// empty and failure states, as rows or as a grid of covers.
struct PagedLibraryList<Item: MusicItem & Identifiable, Header: View, Row: View>: View {
    /// Plural, lower case: "Couldn't load your albums".
    let shelf: String
    let emptyTitle: String
    let emptyMessage: String
    var layout: PickerLayout = .rows
    /// False for a collection whose `nextBatch()` can't be trusted.
    var pages = true
    /// What Return does on a row reached with the Mac's arrow keys.
    var target: (Item) -> PickerRow.Target? = { _ in nil }
    let load: () async throws -> MusicItemCollection<Item>
    @ViewBuilder let header: () -> Header
    @ViewBuilder let row: (Item) -> Row

    /// `nil` until the first batch lands, as distinct from empty.
    @State private var items: MusicItemCollection<Item>?
    @State private var errorMessage: String?
    @State private var isLoadingMore = false
    /// How many covers the grid fits across, for ↑ and ↓.
    @State private var columnCount = 1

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
            } else if let items, items.isEmpty {
                ContentUnavailableView(
                    emptyTitle,
                    systemImage: "music.note",
                    description: Text(emptyMessage)
                )
            } else {
                switch layout {
                case .rows: rows
                case .covers, .roundCovers: covers
                }
            }
        }
        .task { await loadFirstBatch() }
    }

    private var targets: [PickerRow] {
        (items.map(Array.init) ?? []).compactMap { item in
            target(item).map { PickerRow(id: item.id, target: $0) }
        }
    }

    private var isRound: Bool { layout == .roundCovers }

    private var rows: some View {
        List {
            Group {
                header()
                    .listRowSeparator(.hidden)
                if let items {
                    ForEach(items) { row($0) }
                    if pages, items.hasNextBatch {
                        // Rows are built lazily, so this only fetches once the
                        // user scrolls to it.
                        VStack(spacing: 12) {
                            SkeletonRow().opacity(0.5)
                            SkeletonRow().opacity(0.25)
                        }
                        .listRowSeparator(.hidden)
                        .task(id: items.count) { await loadMore() }
                    }
                } else {
                    ForEach(0..<5, id: \.self) { index in
                        SkeletonRow()
                            .opacity(1 - Double(index) * 0.18)
                            .listRowSeparator(.hidden)
                    }
                    .accessibilityLabel("Loading \(shelf)")
                }
            }
            .pickerRows()
        }
        .listStyle(.plain)
        .arrowKeyRows(targets)
    }

    #if os(macOS)
    private static var coverMinimum: CGFloat { 104 }
    private static var inset: CGFloat { 16 }
    #else
    private static var coverMinimum: CGFloat { 140 }
    private static var inset: CGFloat { 20 }
    #endif

    private static var coverSpacing: CGFloat { 14 }

    private var covers: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header()
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: Self.coverMinimum), spacing: Self.coverSpacing, alignment: .top)],
                    alignment: .leading,
                    spacing: 18
                ) {
                    if let items {
                        ForEach(items) { row($0) }
                        if pages, items.hasNextBatch {
                            CoverTile.placeholder(isRound: isRound)
                                .task(id: items.count) { await loadMore() }
                        }
                    } else {
                        ForEach(0..<6, id: \.self) { _ in CoverTile.placeholder(isRound: isRound) }
                    }
                }
                #if os(macOS)
                // As an adaptive grid counts them.
                .onGeometryChange(for: Int.self) {
                    max(1, Int(($0.size.width + Self.coverSpacing) / (Self.coverMinimum + Self.coverSpacing)))
                } action: { columnCount = $0 }
                #endif
            }
            .padding(.horizontal, Self.inset)
            .padding(.vertical, 12)
        }
        .arrowKeyLines(
            stride(from: 0, to: targets.count, by: columnCount).map {
                Array(targets[$0..<min($0 + columnCount, targets.count)])
            },
            isGrid: true
        )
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

extension PagedLibraryList where Header == EmptyView {
    init(
        shelf: String,
        emptyTitle: String,
        emptyMessage: String,
        layout: PickerLayout = .rows,
        pages: Bool = true,
        target: @escaping (Item) -> PickerRow.Target? = { _ in nil },
        load: @escaping () async throws -> MusicItemCollection<Item>,
        @ViewBuilder row: @escaping (Item) -> Row
    ) {
        self.init(
            shelf: shelf,
            emptyTitle: emptyTitle, emptyMessage: emptyMessage,
            layout: layout, pages: pages, target: target, load: load,
            header: { EmptyView() }, row: row
        )
    }
}

/// Same metrics as the real rows, so nothing moves when content arrives.
struct SkeletonRow: View {
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6)
                .fill(.quaternary)
                .frame(width: SongRow.artworkSide, height: SongRow.artworkSide)
            VStack(alignment: .leading, spacing: 7) {
                bar(span: 6)
                bar(span: 4)
                    .opacity(0.6)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .accessibilityHidden(true)
    }

    private func bar(span: Int) -> some View {
        Capsule()
            .fill(.quaternary)
            .frame(height: 11)
            .containerRelativeFrame(.horizontal, count: 10, span: span, spacing: 0)
    }
}

// MARK: - Previews

private func albumsPreview(
    layout: PickerLayout = .rows,
    load: @escaping () async throws -> MusicItemCollection<Album>
) -> some View {
    NavigationStack {
        PagedLibraryList(
            shelf: "albums",
            emptyTitle: "No albums yet",
            emptyMessage: "Albums you add to your library on this Apple ID show up here.",
            layout: layout,
            load: load
        ) { album in
            CoverTile(artwork: album.artwork, title: album.title, subtitle: album.artistName)
        }
    }
    #if os(macOS)
    .frame(width: 520, height: 600)
    #endif
}

#Preview("Loading rows") {
    albumsPreview {
        try await Task.sleep(for: .seconds(600))
        return []
    }
}

#Preview("Loading covers") {
    albumsPreview(layout: .covers) {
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
