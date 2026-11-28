//
//  CoverPalette.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// The loaded cover's colours, sampled once for the window rather than by
/// Practice, so they keep up with a song loaded while Practice is off screen
/// (the Mac's Lists view loads songs in place).
@MainActor
@Observable
final class CoverPalette {
    /// `Artwork.backgroundColor`'s, then the sampled cover's, under the song
    /// they belong to.
    fileprivate(set) var current: (songID: String, palette: ArtworkPalette?)?

    /// The previous song's colours, kept while the next cover is sampled when
    /// its artwork carries no colour of its own (often, for a Mac library
    /// cover), so the screen doesn't flash the system background between them.
    var held: ArtworkPalette? { current?.palette }

    func palette(for song: Song) -> ArtworkPalette? {
        current?.songID == song.id.rawValue ? current?.palette : ArtworkPalette(song.artwork) ?? held
    }

    /// What a screen showing the song is painted in: the song's colours;
    /// while last launch's song is on its way, the ones remembered from it;
    /// with nothing loaded, the house ground. A song whose cover has no
    /// colours keeps the system look.
    static func ground(
        for track: PracticeView.Track?,
        resuming: LastLoadedSong.Stored?,
        held: ArtworkPalette?
    ) -> ArtworkPalette? {
        if let track { return track.palette }
        if let resuming { return held ?? resuming.palette ?? .house }
        return .house
    }
}

extension View {
    /// Samples each loaded song's cover into `cover`, and reports the ground
    /// to whatever paints outside the window's screens (the tab bar, the
    /// floating card's glow, the mini player and menu bar).
    func samplingCover(
        _ cover: CoverPalette,
        controller: PlaybackController,
        sampleTrack: PracticeView.Track?,
        report: @escaping (ArtworkPalette?) -> Void
    ) -> some View {
        modifier(CoverSampling(cover: cover, controller: controller, sampleTrack: sampleTrack, report: report))
    }
}

private struct CoverSampling: ViewModifier {
    let cover: CoverPalette
    let controller: PlaybackController
    let sampleTrack: PracticeView.Track?
    let report: (ArtworkPalette?) -> Void

    private var ground: ArtworkPalette? {
        let palette: ArtworkPalette?? = controller.selectedSong.map { cover.palette(for: $0) } ?? sampleTrack.map(\.palette)
        guard let palette else { return CoverPalette.ground(for: nil, resuming: controller.resuming, held: cover.held) }
        return palette
    }

    func body(content: Content) -> some View {
        content
            // Held under the song's ID, so the song lands in the colours
            // already showing rather than in MusicKit's single colour first.
            .onChange(of: controller.resuming, initial: true) { _, resuming in
                if let resuming {
                    if cover.current == nil, let remembered = resuming.palette {
                        cover.current = (resuming.songID, remembered)
                    }
                } else if controller.selectedSong == nil {
                    cover.current = nil
                }
            }
            .task(id: controller.selectedSong?.id) {
                guard let song = controller.selectedSong else { return }
                if cover.current?.songID != song.id.rawValue {
                    let fallback = ArtworkPalette(song.artwork)
                    // Caching a missing fallback would drop the held palette.
                    if fallback != nil || cover.held == nil {
                        cover.current = (song.id.rawValue, fallback)
                    }
                }
                // A superseded song's sample can land after the next song's
                // fallback was cached, and would evict it.
                let sampled = await ArtworkPalette.sampled(from: song)
                guard !Task.isCancelled else { return }
                guard let sampled else {
                    // A cover without colours: only now let go of the held ones.
                    if cover.current?.songID != song.id.rawValue { cover.current = (song.id.rawValue, nil) }
                    return
                }
                LastLoadedSong.remember(sampled.ground, for: song.id.rawValue)
                withAnimation(.easeInOut(duration: 0.4)) {
                    cover.current = (song.id.rawValue, sampled)
                }
            }
            .onChange(of: ground, initial: true) { _, ground in
                report(ground)
            }
    }
}
