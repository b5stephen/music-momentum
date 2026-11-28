//
//  PlayerBar.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit
import SwiftData
import SwiftUI

/// Lists' player, rising from the foot of the table in the cover's colours.
/// Collapsed it's the mini player laid out flat; expanded it adds the lane,
/// which plays the song's loops and markers but doesn't make them (Practice
/// does). Its controls are on the right, so the timeline gets the width.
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
    @State private var viewport = TimelineViewport()
    @State private var speedEditRequest = 0
    /// How far the handle has been dragged up, while it's held.
    @State private var drag: CGFloat = 0

    static let collapsedHeight: CGFloat = 92
    static let expandedHeight: CGFloat = 330
    /// Below this the expanded layout's right column no longer fits.
    private static let minExpandedHeight: CGFloat = 220
    private static let radius: CGFloat = 14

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

    private var height: CGFloat {
        let base = isExpanded ? expandedHeight : Self.collapsedHeight
        return min(max(base + drag, Self.collapsedHeight), expandedHeight)
    }

    /// Whichever detent the bar is nearer while it's dragged.
    private var showsExpanded: Bool {
        height > (Self.collapsedHeight + expandedHeight) / 2
    }

    var body: some View {
        if let track {
            bar(track)
        } else if let resuming = controller.resuming, let title = resuming.title {
            ResumingLabel(title: title, artistName: resuming.artistName, alignment: .leading)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: Self.collapsedHeight, alignment: .leading)
                .modifier(ArtworkGround(palette: resuming.palette, isPlaying: false))
                .clipShape(shape)
        }
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: Self.radius, topTrailingRadius: Self.radius)
    }

    private func bar(_ track: PracticeView.Track) -> some View {
        let clips = savedSong?.sortedClips ?? []
        return Group {
            if showsExpanded {
                expanded(track, clips: clips)
            } else {
                collapsed(track, clips: clips)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: .top)
        .overlay(alignment: .top) { handle }
        .modifier(ArtworkGround(palette: track.palette, isPlaying: controller.isPlaying))
        .background { if track.palette == nil { Rectangle().fill(.bar) } }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.1), lineWidth: 1) }
        .shadow(color: .black.opacity(0.3), radius: 18, y: -4)
        .focusedSceneValue(\.practiceActions, controller.surfaceActions(
            savedSong: savedSong,
            hasTrack: true,
            leavesKeysToList: true,
            editSpeed: { speedEditRequest += 1 }
        ))
        .onChange(of: track.id) { viewport.fit() }
        .onChange(of: controller.playbackTime) { old, new in
            guard let duration = controller.duration else { return }
            viewport.follow(playhead: new, previous: old, duration: duration)
        }
    }

    // MARK: - Handle

    /// Drags between the two heights, snapping to the nearer; a click toggles.
    private var handle: some View {
        Capsule()
            .fill(.primary.opacity(0.32))
            .frame(width: 38, height: 5)
            .frame(width: 90, height: 16)
            .contentShape(.rect)
            .onTapGesture { toggle() }
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .onChanged { drag = -$0.translation.height }
                    .onEnded { _ in
                        let expand = showsExpanded
                        withAnimation(.snappy) {
                            isExpanded = expand
                            drag = 0
                        }
                    }
            )
            .pointerStyle(.rowResize)
            .help(isExpanded ? "Drag down or click to collapse" : "Drag up or click to expand")
            .accessibilityElement()
            .accessibilityLabel("Player height")
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { toggle() }
    }

    private func toggle() {
        withAnimation(.snappy) { isExpanded.toggle() }
    }

    // MARK: - Collapsed

    private func collapsed(_ track: PracticeView.Track, clips: [SongMarker]) -> some View {
        HStack(spacing: 18) {
            CoverArt(artwork: track.artwork, songID: track.id, side: 60, radius: 7)
                .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
            titleBlock(track, size: 15)
                .frame(width: 190, alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                loopMenu(clips, size: 12)
                HStack(spacing: 10) {
                    timeText(controller.playbackTime)
                    LoopProgressBar(time: controller.playbackTime, duration: controller.duration, loops: controller.loop?.ranges ?? [])
                    timeText(controller.duration ?? 0)
                }
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 12) {
                SpeedChip(controller: controller, savedSpeed: savedSong?.speed, palette: track.palette, editRequest: speedEditRequest)
                Rectangle().fill(.primary.opacity(0.2)).frame(width: 1, height: 26)
                skipButton("backward.end.fill", label: "Previous loop", clip: controller.clip(.previous, in: clips))
                playButton(side: 42)
                skipButton("forward.end.fill", label: "Next loop", clip: controller.clip(.next, in: clips))
                loopButton
                chevron(up: true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .frame(height: Self.collapsedHeight)
    }

    // MARK: - Expanded

    private func expanded(_ track: PracticeView.Track, clips: [SongMarker]) -> some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    CoverArt(artwork: track.artwork, songID: track.id, side: 52, radius: 7)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
                    titleBlock(track, size: 20)
                }
                loopMenu(clips, size: 13)
                Spacer(minLength: 0)
                PlaybackScrubber(
                    position: controller.playbackTime,
                    duration: controller.duration,
                    markers: laneMarkers,
                    pointNameDuration: 3 * controller.playbackRate,
                    onScrub: { _ in controller.isScrubbing = true },
                    isLoopOn: controller.isLoopOn,
                    laneActions: laneActions,
                    viewport: $viewport,
                    onCommit: { controller.endScrub(at: $0) }
                )
            }
            .frame(maxWidth: .infinity)

            Rectangle().fill(.primary.opacity(0.14)).frame(width: 1)

            VStack(spacing: 12) {
                HStack {
                    Spacer()
                    chevron(up: false)
                }
                HStack(spacing: 18) {
                    SpeedWheelPicker(
                        speed: $controller.playbackRate,
                        savedSpeed: savedSong?.speed,
                        diameter: min(150, max(96, expandedHeight - 180)),
                        editRequest: speedEditRequest
                    )
                    VStack(spacing: 14) {
                        HStack(spacing: 8) {
                            iconButton("gobackward.10", label: "Back 10 seconds", help: "Back 10 seconds (\u{2190})") { controller.skip(by: -10) }
                            playButton(side: 50)
                            iconButton("goforward.10", label: "Forward 10 seconds", help: "Forward 10 seconds (\u{2192})") { controller.skip(by: 10) }
                        }
                        HStack(spacing: 10) {
                            iconButton("backward.end.alt", label: "Restart", help: "Restart (\u{2318}\u{2190})", glass: true) { controller.restart() }
                            loopButton
                        }
                    }
                }
                VolumeSlider(tint: track.palette?.foreground, hidesWhenFixed: true)
                    .frame(width: 230)
                    .help("System volume")
            }
            .frame(width: 330)
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .frame(height: expandedHeight)
    }

    private var laneMarkers: [PlaybackScrubber.Marker] {
        (savedSong?.sortedMarkers ?? []).map {
            .init(
                id: $0.persistentModelID,
                name: $0.name,
                start: $0.startTime,
                end: $0.endTime,
                isLooping: controller.isLooping($0)
            )
        }
    }

    private var laneActions: MarkerLaneActions {
        MarkerLaneActions(
            canEdit: false,
            clip: { if let marker = marker(for: $0.id) { controller.choose(marker, chaining: $1) } },
            point: { if let marker = marker(for: $0.id) { controller.choose(marker) } },
            jump: { if let marker = marker(for: $0.id) { controller.jump(to: marker) } }
        )
    }

    private func marker(for id: AnyHashable) -> SongMarker? {
        savedSong?.markers?.first { $0.persistentModelID == id as? PersistentIdentifier }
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

    private func loopMenu(_ clips: [SongMarker], size: CGFloat) -> some View {
        LoopScopeMenu(controller: controller, markers: savedSong?.sortedMarkers ?? [], chevronSize: size * 0.7) {
            Text(controller.loopCaption(clips: clips))
                .font(.system(size: size, weight: .medium))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(.primary.opacity(controller.isLoopOn ? 1 : 0.6))
        .fixedSize()
    }

    private func timeText(_ time: TimeInterval) -> some View {
        Text(PlaybackScrubber.timeLabel(time))
            .font(.system(size: 11, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }

    private func skipButton(_ systemImage: String, label: String, clip: SongMarker?) -> some View {
        Button {
            if let clip { controller.choose(clip) }
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 16))
                .frame(width: 30, height: 30)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(clip == nil)
        .opacity(clip == nil ? 0.35 : 1)
        .help(clip.map { "\(label): \($0.name)" } ?? "No \(label.lowercased())")
        .accessibilityLabel(label)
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

    private var loopButton: some View {
        Button {
            controller.toggleLoop()
        } label: {
            Label("Loop", systemImage: "repeat")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(controller.isLoopOn ? AnyShapeStyle(onAccent) : AnyShapeStyle(.primary))
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background {
                    if controller.isLoopOn { Capsule().fill(.tint) }
                }
                .modifier(LoopGlass(isOn: controller.isLoopOn))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help("Loop on or off (L)")
        .accessibilityLabel("Loop")
        .accessibilityAddTraits(controller.isLoopOn ? .isSelected : [])
    }

    private func iconButton(
        _ systemImage: String, label: String, help: String, glass: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: glass ? 13 : 20, weight: glass ? .semibold : .regular))
                .frame(width: glass ? 30 : 36, height: glass ? 30 : 36)
                .modifier(OptionalGlass(isOn: glass))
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

/// Glass while off; on, the solid fill behind it stands alone.
private struct LoopGlass: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn { content } else { content.modifier(ButtonGlass()) }
    }
}

private struct OptionalGlass: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn { content.modifier(ButtonGlass()) } else { content }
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

#Preview("Expanded", traits: .fixedLayout(width: 1100, height: 380)) {
    barPreview(expanded: true)
}

#Preview("Expanded, short window", traits: .fixedLayout(width: 1100, height: 280)) {
    barPreview(expanded: true, maxHeight: 230)
}

#Preview("No palette", traits: .fixedLayout(width: 1100, height: 160)) {
    barPreview(expanded: false, palette: nil)
}

#Preview("Restoring", traits: .fixedLayout(width: 1100, height: 160)) {
    barPreview(expanded: false, resuming: true)
}
#endif
