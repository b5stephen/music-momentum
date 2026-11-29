//
//  PlayerBar.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit
import SwiftData
import SwiftUI

/// Lists' player, rising from the foot of the table in the cover's colours.
/// Collapsed it's the mini player laid out flat; expanded it's Practice in
/// the bar's layout (`PracticeView.isBar`), so Mark, A·B and the lane work
/// as they do there.
struct PlayerBar: View {
    @Bindable var controller: PlaybackController
    /// Stands in for a loaded song; see `SampleSong`.
    var sampleTrack: PracticeView.Track?
    @Binding var isExpanded: Bool
    /// The tallest the bar may grow, so a short window keeps some of the
    /// table above it.
    var maxHeight: CGFloat = .infinity

    @Environment(CoverPalette.self) private var cover: CoverPalette?
    @Environment(\.onAccent) private var onAccent
    @Query private var savedSongs: [SavedSong]
    @State private var speedEditRequest = 0

    static let collapsedHeight: CGFloat = 92
    static let expandedHeight: CGFloat = 330
    /// Below this the expanded layout's lane and transport no longer fit.
    private static let minExpandedHeight: CGFloat = 300

    private var track: PracticeView.Track? {
        guard let song = controller.selectedSong else { return sampleTrack }
        return PracticeView.Track(
            id: song.id.rawValue,
            catalogID: song.catalogID,
            title: song.title,
            artistName: song.artistName,
            albumTitle: song.albumTitle,
            palette: cover?.palette(for: song) ?? ArtworkPalette(song.artwork),
            artwork: song.artwork
        )
    }

    private var savedSong: SavedSong? {
        guard let track else { return nil }
        return savedSongs.first { $0.matches(songID: track.id, catalogID: track.catalogID) }
    }

    private var expandedHeight: CGFloat {
        min(Self.expandedHeight, max(Self.minExpandedHeight, maxHeight))
    }

    var body: some View {
        if let track {
            bar(track)
        } else if let resuming = controller.resuming, let title = resuming.title {
            ResumingLabel(title: title, artistName: resuming.artistName, alignment: .leading)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: Self.collapsedHeight, alignment: .leading)
                .modifier(ArtworkGround(palette: resuming.palette, isPlaying: false))
                .clipped()
                .overlay(alignment: .top) { topEdge }
        }
    }

    private var topEdge: some View {
        Rectangle().fill(.primary.opacity(0.1)).frame(height: 1)
    }

    private func bar(_ track: PracticeView.Track) -> some View {
        let clips = savedSong?.sortedClips ?? []
        return Group {
            if isExpanded {
                expanded
            } else {
                collapsed(track, clips: clips)
                    .focusedSceneValue(\.practiceActions, controller.surfaceActions(
                        savedSong: savedSong,
                        hasTrack: true,
                        leavesKeysToList: true,
                        editSpeed: { speedEditRequest += 1 }
                    ))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: isExpanded ? expandedHeight : Self.collapsedHeight, alignment: .top)
        .modifier(ArtworkGround(palette: track.palette, isPlaying: controller.isPlaying))
        .background { if track.palette == nil { Rectangle().fill(.bar) } }
        .clipped()
        .overlay(alignment: .top) { topEdge }
        .shadow(color: .black.opacity(0.3), radius: 18, y: -4)
    }

    private func toggle() {
        withAnimation(.snappy) { isExpanded.toggle() }
    }

    // MARK: - Collapsed

    /// As the window narrows, the ±10 skips go first, then the cover, then
    /// the times, with the spacing tightened, so the narrowest Lists (a 720pt
    /// window beside the widest sidebar) still fits. Speed, play, Loop and the
    /// chevron always stay: the speed chip used to be the one control without
    /// a fixed width, so it was squeezed to "…" first. `ViewThatFits` measures
    /// each row at its ideal width, so the flexible parts give their minimums
    /// as their ideal.
    private func collapsed(_ track: PracticeView.Track, clips: [SongMarker]) -> some View {
        ViewThatFits(in: .horizontal) {
            collapsedRow(track, clips: clips, showsCover: true, showsSkips: true)
            collapsedRow(track, clips: clips, showsCover: true, showsSkips: false)
            collapsedRow(track, clips: clips, showsCover: false, showsSkips: false)
            collapsedRow(track, clips: clips, showsCover: false, showsSkips: false, compact: true)
        }
        .padding(.horizontal, 18)
        .frame(height: Self.collapsedHeight)
    }

    private func collapsedRow(_ track: PracticeView.Track, clips: [SongMarker], showsCover: Bool, showsSkips: Bool, compact: Bool = false) -> some View {
        HStack(spacing: compact ? 12 : 18) {
            if showsCover {
                CoverArt(artwork: track.artwork, songID: track.id, side: 60, radius: 7)
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
            }
            titleBlock(track, size: 15)
                .frame(minWidth: 90, idealWidth: 90, maxWidth: 190, alignment: .leading)
                .layoutPriority(1)
            VStack(alignment: .leading, spacing: 8) {
                loopMenu(clips, size: 12, truncates: compact)
                HStack(spacing: 10) {
                    if !compact { timeText(controller.playbackTime) }
                    LoopProgressBar(time: controller.playbackTime, duration: controller.duration, loops: controller.loop?.ranges ?? [])
                    if !compact { timeText(controller.duration ?? 0) }
                }
            }
            .frame(minWidth: compact ? 100 : 160, idealWidth: compact ? 100 : 160, maxWidth: .infinity, alignment: .leading)
            HStack(spacing: compact ? 8 : 12) {
                SpeedChip(controller: controller, savedSpeed: savedSong?.speed, palette: track.palette, editRequest: speedEditRequest)
                    .fixedSize()
                if !compact {
                    Rectangle().fill(.primary.opacity(0.2)).frame(width: 1, height: 26)
                }
                if showsSkips {
                    skipButton("gobackward.10", label: "Back 10 seconds", help: "Back 10 seconds (\u{2190})") { controller.skip(by: -10) }
                }
                playButton(side: 42)
                if showsSkips {
                    skipButton("goforward.10", label: "Forward 10 seconds", help: "Forward 10 seconds (\u{2192})") { controller.skip(by: 10) }
                }
                loopButton
                chevron(up: true)
            }
            .fixedSize()
        }
    }

    // MARK: - Expanded

    /// Practice supplies the menus' actions here, with marking and A·B.
    private var expanded: some View {
        PracticeView(controller: controller, previewTrack: sampleTrack, isBar: true)
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
            .frame(height: expandedHeight)
            .overlay(alignment: .topTrailing) {
                chevron(up: false)
                    .padding(.top, 14)
                    .padding(.trailing, 18)
            }
    }

    // MARK: - Parts

    private func titleBlock(_ track: PracticeView.Track, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(track.title)
                .font(.system(size: size, weight: .bold))
                .lineLimit(1)
                .help(track.title)
            Text(track.artistName)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func loopMenu(_ clips: [SongMarker], size: CGFloat, truncates: Bool = false) -> some View {
        LoopScopeMenu(controller: controller, markers: savedSong?.sortedMarkers ?? [], chevronSize: size * 0.7) {
            Text(controller.loopCaption(clips: clips))
                .font(.system(size: size, weight: .medium))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(.primary.opacity(controller.isLoopOn ? 1 : 0.6))
        .fixedSize(horizontal: !truncates, vertical: false)
    }

    private func timeText(_ time: TimeInterval) -> some View {
        Text(PlaybackScrubber.timeLabel(time))
            .font(.system(size: 11, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }

    /// A solid text-colour fill with dark ink, as on Practice.
    private func playButton(side: CGFloat) -> some View {
        Button {
            controller.togglePlayPause()
        } label: {
            Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: side * 0.42))
                .foregroundStyle(onAccent)
                .frame(width: side, height: side)
                .background(Circle().fill(.tint))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help("Play or pause (Space)")
        .accessibilityLabel(controller.isPlaying ? "Pause" : "Play")
    }

    /// iPhone's round glyph, filled coral when on.
    private var loopButton: some View {
        Button {
            controller.toggleLoop()
        } label: {
            Image(systemName: "repeat")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(controller.isLoopOn ? AnyShapeStyle(onAccent) : AnyShapeStyle(.primary))
                .frame(width: 30, height: 30)
                .background {
                    if controller.isLoopOn { Circle().fill(.tint) }
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help("Loop on or off (L)")
        .accessibilityLabel("Loop")
        .accessibilityAddTraits(controller.isLoopOn ? .isSelected : [])
    }

    private func skipButton(
        _ systemImage: String, label: String, help: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 16))
                .frame(width: 30, height: 30)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(label)
    }

    private func chevron(up: Bool) -> some View {
        Button { toggle() } label: {
            Image(systemName: up ? "chevron.up" : "chevron.down")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 28)
                .modifier(ButtonGlass())
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(up ? "Expand the player" : "Collapse the player")
        .accessibilityLabel(up ? "Expand player" : "Collapse player")
    }
}

// MARK: - Previews

private let previewPalette = ArtworkPalette(cover: OKLCH(red: 0.43, green: 0.16, blue: 0.37))

@MainActor
private func barPreview(expanded: Bool, maxHeight: CGFloat = .infinity, palette: ArtworkPalette? = previewPalette, resuming: Bool = false) -> some View {
    let container = try! AppSchema.inMemoryContainer()
    let context = container.mainContext
    let song = SavedSong.save(
        songID: "6", title: "Half Moon Motel", artistName: "The Velvet Arcade",
        artworkData: nil, speed: 0.7, in: context
    )
    SongMarker.add(to: song, name: "Verse 1", startTime: 18, endTime: nil, in: context)
    let chorus = SongMarker.add(to: song, name: "Chorus", startTime: 62, endTime: 96, in: context)
    SongMarker.add(to: song, name: "Verse 2", startTime: 96, endTime: nil, in: context)
    SongMarker.add(to: song, name: "Bridge riff", startTime: 174, endTime: 190, in: context)
    SongMarker.add(to: song, name: "Outro", startTime: 220, endTime: nil, in: context)
    let controller = PlaybackController()
    #if DEBUG
    controller.sampleDuration = 264
    if resuming {
        controller.showResuming(.init(songID: "6", title: "Half Moon Motel", artistName: "The Velvet Arcade", ground: palette?.ground))
    }
    #endif
    controller.playbackRate = 0.7
    controller.toggleLoop()
    controller.loop(only: chorus)
    controller.seek(to: 74)
    return VStack(spacing: 0) {
        Spacer()
        PlayerBar(
            controller: controller,
            sampleTrack: resuming ? nil : .init(id: "6", title: "Half Moon Motel", artistName: "The Velvet Arcade", palette: palette),
            isExpanded: .constant(expanded),
            maxHeight: maxHeight
        )
    }
    .modelContainer(container)
}

#Preview("Collapsed", traits: .fixedLayout(width: 1100, height: 160)) {
    barPreview(expanded: false)
}

#Preview("Collapsed, narrow", traits: .fixedLayout(width: 560, height: 160)) {
    barPreview(expanded: false)
}

#Preview("Collapsed, narrowest", traits: .fixedLayout(width: 440, height: 160)) {
    barPreview(expanded: false)
}

#Preview("Expanded", traits: .fixedLayout(width: 1100, height: 380)) {
    barPreview(expanded: true)
}

#Preview("Expanded, narrow", traits: .fixedLayout(width: 560, height: 380)) {
    barPreview(expanded: true)
}

#Preview("Expanded, short window", traits: .fixedLayout(width: 1100, height: 360)) {
    barPreview(expanded: true, maxHeight: 230)
}

#Preview("No palette", traits: .fixedLayout(width: 1100, height: 160)) {
    barPreview(expanded: false, palette: nil)
}

#Preview("Restoring", traits: .fixedLayout(width: 1100, height: 160)) {
    barPreview(expanded: false, resuming: true)
}
#endif
