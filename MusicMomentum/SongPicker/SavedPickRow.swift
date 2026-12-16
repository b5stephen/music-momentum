//
//  SavedPickRow.swift
//  MusicMomentum
//

import MusicKit
import SwiftData
import SwiftUI

/// A saved song offered for picking ("Practised Lately", search's Saved
/// section). Its `Song` has to be looked up first, so the row owns the
/// spinner and the "not in your library any more" state.
struct SavedPickRow: View {
    let song: SavedSong
    var showsMarkers = false
    let onSelect: (Song) -> Void

    @Environment(\.pickedSong) private var picked
    @Environment(\.songPick) private var pick
    @State private var isLoading = false
    @State private var isMissing = false
    #if os(macOS)
    @State private var isHovered = false
    #endif

    var body: some View {
        #if os(macOS)
        row.contextMenu { actions }
        #else
        row
            .contextMenu { actions } preview: { SongPreviewCard(saved: song) }
        #endif
    }

    private var actions: SongActions {
        SongActions(saved: song) { [song] in
            try? await SongLookup.song(saved: song)
        }
    }

    @ViewBuilder
    private var row: some View {
        let label = SavedPickRowLabel(song: song, showsMarkers: showsMarkers, isLoading: isLoading, isMissing: isMissing)
        #if os(macOS)
        HStack(spacing: 8) {
            // Not on the whole row; see `SongPickerRow`.
            label
                .contentShape(.rect)
                .onTapGesture(count: 2) { open(confirming: true) }
                .simultaneousGesture(TapGesture().onEnded { open(confirming: false) })
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { open(confirming: false) }
            if pick != nil, isHovered || picked?.savedID == song.songID {
                SongQuickActions(saved: song) { [song] in
                    try? await SongLookup.song(saved: song)
                }
            }
        }
        .pickerRowInsets()
        .background(.primary.opacity(picked?.savedID == song.songID ? 0.14 : isHovered ? 0.06 : 0), in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .pickerRowWidth()
        #else
        HStack(spacing: 4) {
            Button {
                open(confirming: true)
            } label: {
                label
            }
            .buttonStyle(.plain)
            if pick != nil {
                RowMenuButton { actions }
            }
        }
        #endif
    }

    /// `confirming` is false on a Mac's single click, which only picks the
    /// song for the sheet's Open or Add button.
    private func open(confirming: Bool) {
        isLoading = true
        isMissing = false
        if !confirming { picked?.pick(saved: song) }
        Task {
            let found = try? await SongLookup.song(saved: song)
            isLoading = false
            guard let found else {
                isMissing = true
                return
            }
            if confirming {
                onSelect(found)
            } else if picked?.savedID == song.songID {
                // Unless another row was picked during the lookup.
                picked?.song = found
            }
        }
    }
}

private struct SavedPickRowLabel: View {
    let song: SavedSong
    let showsMarkers: Bool
    let isLoading: Bool
    let isMissing: Bool

    @Environment(\.groundForeground) private var groundForeground

    #if os(macOS)
    private static let artworkSide = SongRow.artworkSide
    #else
    private static let artworkSide: CGFloat = 38
    #endif

    var body: some View {
        HStack(spacing: 12) {
            SavedSongArtwork(song: song, side: Self.artworkSide, isLoading: isLoading)
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.body)
                    .lineLimit(1)
                // Yellow on the icon only: red text reads as the coral tint.
                HStack(spacing: 4) {
                    if isMissing {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                    }
                    Text(isMissing ? "Not in your library any more" : subtitle)
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text("\(song.percent)%")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(groundForeground ?? .accentText)
        }
        .contentShape(Rectangle())
    }

    private var subtitle: String {
        let count = (song.markers ?? []).count
        guard showsMarkers, count > 0 else { return song.artistName }
        return "\(song.artistName) · \(count) \(count == 1 ? "marker" : "markers")"
    }
}
