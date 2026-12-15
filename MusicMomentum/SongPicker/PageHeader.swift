//
//  PageHeader.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// The top of an album, playlist or artist page: the cover once, rather than
/// on every track. Beside the cover rather than over it, Music's way, so the
/// tracks, which are what's being picked from, start above the fold.
struct PageHeader: View {
    let artwork: Artwork?
    var fallback = "music.note"
    /// Artists are round, as everywhere in Music.
    var isRound = false
    let title: String
    var byline: String?
    /// Where the byline leads: an album's artist.
    var bylinePage: LibraryPage?
    var detail: String?

    @Environment(\.pickerNavigator) private var navigator
    @Environment(\.groundForeground) private var groundForeground

    #if os(macOS)
    private static let side: CGFloat = 96
    #else
    private static let side: CGFloat = 120
    #endif

    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            cover
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    #if os(macOS)
                    .font(.headline)
                    #else
                    .font(.title3.weight(.semibold))
                    #endif
                    .lineLimit(3)
                byline.map(bylineView)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }

    private var cover: some View {
        Group {
            if let artwork {
                ArtworkImage(artwork, width: Self.side, height: Self.side)
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: fallback)
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .frame(width: Self.side, height: Self.side)
        .clipShape(isRound ? AnyShape(.circle) : AnyShape(.rect(cornerRadius: 10)))
        .accessibilityHidden(true)
    }

    /// A button onto the picker's stack rather than a `NavigationLink`, which
    /// would make the whole list row a link with a disclosure chevron.
    @ViewBuilder
    private func bylineView(_ byline: String) -> some View {
        if let bylinePage, let navigator {
            Button(byline) { navigator.path.append(bylinePage) }
                .buttonStyle(.borderless)
                .foregroundStyle(groundForeground ?? .accentText)
                .lineLimit(1)
        } else {
            Text(byline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

#Preview("Album") {
    PageHeader(
        artwork: nil,
        fallback: "square.stack",
        title: "Axis: Bold as Love",
        byline: "The Jimi Hendrix Experience",
        detail: "Rock · 1967 · 13 songs"
    )
    .padding()
}

#Preview("Artist") {
    PageHeader(artwork: nil, fallback: "music.microphone", isRound: true, title: "Jimi Hendrix", detail: "Rock")
        .padding()
}
