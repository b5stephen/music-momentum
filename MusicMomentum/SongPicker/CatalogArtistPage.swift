//
//  CatalogArtistPage.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// An artist from Apple Music, whose albums aren't in the library, so it's
/// their top songs and albums from the catalog, as Music's artist page is.
/// Top Songs lead, as what's likeliest practised; albums are a shelf, which
/// as a list pushed the songs' neighbours off the screen.
struct CatalogArtistPage: View {
    let artist: Artist
    let onSelect: (Song) -> Void

    @State private var loaded: Artist?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let errorMessage {
                ContentUnavailableView(
                    "Couldn't load \(artist.name)",
                    systemImage: "exclamationmark.triangle",
                    description: Text(errorMessage)
                )
            } else {
                List {
                    Group {
                        PageHeader(
                            artwork: artist.artwork ?? loaded?.artwork,
                            fallback: "music.microphone",
                            isRound: true,
                            title: artist.name,
                            detail: (loaded ?? artist).genreNames?.first(where: { $0 != "Music" })
                        )
                        .listRowSeparator(.hidden)
                        if let loaded {
                            sections(loaded)
                        } else {
                            ForEach(0..<5, id: \.self) { index in
                                SkeletonRow()
                                    .opacity(1 - Double(index) * 0.18)
                                    .listRowSeparator(.hidden)
                            }
                            .accessibilityLabel("Loading \(artist.name)")
                        }
                    }
                    .pickerRows()
                }
                .listStyle(.plain)
                .arrowKeyRows((loaded?.topSongs ?? []).map { PickerRow(id: $0.id, target: .song($0)) })
            }
        }
        .task {
            guard loaded == nil else { return }
            do {
                loaded = try await artist.with([.topSongs, .albums])
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private func sections(_ loaded: Artist) -> some View {
        if let songs = loaded.topSongs, !songs.isEmpty {
            Section {
                ForEach(songs) { song in
                    SongPickerRow(song: song, onSelect: onSelect) {
                        SongRow(song: song, detail: .album)
                    }
                }
            } header: {
                SectionTitle("Top Songs")
            }
        }
        if let albums = loaded.albums, !albums.isEmpty {
            Section {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(albums) { album in
                            AlbumTile(album: album, source: .catalog, subtitle: album.releaseYear, side: Self.shelfSide)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, Self.shelfInset)
                    .padding(.vertical, 6)
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } header: {
                PickerLink(LibraryPage.artistAlbums(artist)) {
                    SectionTitle("Albums", showsChevron: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    #if os(macOS)
    private static let shelfSide: CGFloat = 96
    private static let shelfInset: CGFloat = 10
    #else
    private static let shelfSide: CGFloat = 112
    private static let shelfInset: CGFloat = 20
    #endif
}
