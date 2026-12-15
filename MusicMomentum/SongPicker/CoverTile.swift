//
//  CoverTile.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// A cover with its title under it, as Music's shelves and grids show
/// albums: the cover is what's recognised before the name is read.
struct CoverTile: View {
    let artwork: Artwork?
    let title: String
    var subtitle: String?
    var fallback = "music.note"
    /// `nil` fills the width offered, as a grid column does.
    var side: CGFloat?
    var isPicked = false
    /// Artists are round, as everywhere in Music, with the name centred.
    var isRound = false
    /// In place of the fallback symbol, to tell coverless tiles apart.
    var initials: String?

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: isRound ? .center : .leading, spacing: 5) {
            cover
            VStack(alignment: isRound ? .center : .leading, spacing: 1) {
                Text(title)
                    .font(.footnote.weight(.medium))
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(width: side, alignment: .leading)
        .contentShape(.rect)
        #if os(iOS)
        .hoverEffect(.lift)
        #else
        .onHover { isHovered = $0 }
        #endif
        .accessibilityElement(children: .combine)
    }

    private static func shape(isRound: Bool) -> RoundedRectangle {
        isRound ? RoundedRectangle(cornerRadius: 999, style: .circular) : RoundedRectangle(cornerRadius: 8)
    }

    private var cover: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .frame(width: side)
            // What shows until the cover arrives.
            .background(.quaternary)
            .overlay {
                if let artwork {
                    GeometryReader { proxy in
                        ArtworkImage(artwork, width: proxy.size.width, height: proxy.size.width)
                    }
                } else if let initials, !initials.isEmpty {
                    Text(initials)
                        .font(.title.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: fallback)
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
            }
            .overlay { Color.primary.opacity(isHovered ? 0.08 : 0) }
            .clipShape(Self.shape(isRound: isRound))
            .overlay {
                if isPicked {
                    Self.shape(isRound: isRound).strokeBorder(.primary.opacity(0.6), lineWidth: 2)
                }
            }
    }

    /// A blank tile of the same size, while the shelf or grid loads.
    static func placeholder(side: CGFloat? = nil, isRound: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            shape(isRound: isRound)
                .fill(.quaternary)
                .aspectRatio(1, contentMode: .fit)
                .frame(width: side)
            VStack(alignment: .leading, spacing: 4) {
                bar(side: side, fraction: 0.8)
                bar(side: side, fraction: 0.5).opacity(0.6)
            }
            .padding(.top, 3)
        }
        .frame(width: side, alignment: .leading)
        .accessibilityHidden(true)
    }

    private static func bar(side: CGFloat?, fraction: CGFloat) -> some View {
        Capsule()
            .fill(.quaternary)
            .frame(height: 9)
            .frame(width: side.map { $0 * fraction })
            .padding(.trailing, side == nil ? (1 - fraction) * 100 : 0)
    }
}

#Preview("Tiles") {
    HStack(alignment: .top, spacing: 14) {
        CoverTile(artwork: nil, title: "Axis: Bold as Love", subtitle: "Jimi Hendrix", fallback: "square.stack", side: 112)
        CoverTile(artwork: nil, title: "The Sky Is Crying", subtitle: "Stevie Ray Vaughan", fallback: "square.stack", side: 112, isPicked: true)
        CoverTile(artwork: nil, title: "Mara Ellis", side: 112, isPicked: true, isRound: true, initials: "ME")
        CoverTile.placeholder(side: 112)
    }
    .padding()
}
