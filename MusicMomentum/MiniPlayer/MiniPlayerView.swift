//
//  MiniPlayerView.swift
//  MusicMomentum
//

#if os(macOS)
import AppKit
import SwiftData
import SwiftUI

/// The mini player: a floating card that is its own window, painted with the
/// cover's mesh. Everything it does goes through the one controller, with the
/// same rules as Practice's timeline.
struct MiniPlayerView: View {
    @Bindable var controller: PlaybackController
    let track: PracticeView.Track?

    @Environment(MiniPlayerSwitch.self) private var miniSwitch
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.onAccent) private var onAccent
    @Query private var savedSongs: [SavedSong]
    @State private var speedEditRequest = 0

    static let size = CGSize(width: 452, height: 120)
    private static let radius: CGFloat = 20

    private var savedSong: SavedSong? {
        guard let track else { return nil }
        return savedSongs.best(songID: track.id, catalogID: track.catalogID, albumTitle: track.albumTitle)
    }

    private var groundPalette: ArtworkPalette? { track?.palette ?? controller.resuming?.palette }

    var body: some View {
        Group {
            if let track {
                card(track, clips: savedSong?.sortedClips ?? [])
            } else {
                empty
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .modifier(ArtworkGround(palette: groundPalette, isPlaying: controller.isPlaying))
        .background { if groundPalette == nil { Color.systemBackground } }
        .clipShape(.rect(cornerRadius: Self.radius))
        .overlay { RoundedRectangle(cornerRadius: Self.radius).strokeBorder(.primary.opacity(0.14), lineWidth: 1) }
        .background(WindowAccessor { window in
            // A borderless window has no shadow of its own; the system draws
            // this one round the card's rounded alpha.
            window.hasShadow = true
            window.collectionBehavior.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary])
            DispatchQueue.main.async { window.invalidateShadow() }
        })
        // `.windowBackgroundDragBehavior` only reaches bare window, and the
        // card covers all of it. Buttons and the speed chip keep their own
        // clicks and drags; anywhere else moves the window.
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents(true)
        .onChange(of: controller.surfaceActionsState(savedSong: savedSong, songID: track?.id), initial: true) {
            miniSwitch.actions = controller.surfaceActions(savedSong: savedSong, hasTrack: track != nil) {
                speedEditRequest += 1
            }
        }
        .onAppear { miniSwitch.miniAppeared() }
        .onDisappear {
            miniSwitch.actions = nil
            miniSwitch.miniDisappeared()
        }
    }

    // MARK: - Card

    private func card(_ track: PracticeView.Track, clips: [SongMarker]) -> some View {
        let previous = controller.clip(.previous, in: clips)
        let next = controller.clip(.next, in: clips)
        return HStack(spacing: 14) {
            CoverArt(artwork: track.artwork, songID: track.id, side: 96, radius: 9)
                .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title)
                            .font(.system(size: 13, weight: .bold))
                            .lineLimit(1)
                        LoopScopeMenu(controller: controller, markers: savedSong?.sortedMarkers ?? [], chevronSize: 7) {
                            Text(controller.loopCaption(clips: clips))
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                        .foregroundStyle(.secondary.opacity(controller.isLoopOn ? 1 : 0.7))
                        .accessibilityValue(controller.loopCaption(clips: clips))
                    }
                    Spacer(minLength: 0)
                    SpeedChip(controller: controller, savedSpeed: savedSong?.speed, palette: track.palette, editRequest: speedEditRequest)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    skipButton("backward.end.fill", label: "Previous loop", hint: "Previous loop", clip: previous)
                    playButton
                    skipButton("forward.end.fill", label: "Next loop", hint: "Next loop", clip: next)
                    Spacer(minLength: 0)
                    loopButton
                    expandButton
                }
                Spacer(minLength: 0)
                LoopProgressBar(time: controller.playbackTime, duration: controller.duration, loops: controller.loop?.ranges ?? [])
            }
            .padding(.vertical, 1)
            .padding(.trailing, 2)
        }
        .padding(12)
    }

    private var empty: some View {
        HStack {
            if let title = controller.resuming?.title {
                ResumingLabel(title: title, artistName: controller.resuming?.artistName, alignment: .leading)
            } else {
                Text("No song loaded")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            expandButton
        }
        .padding(.horizontal, 20)
    }


    // MARK: - Controls

    private func skipButton(_ systemImage: String, label: String, hint: String, clip: SongMarker?) -> some View {
        Button {
            if let clip { controller.choose(clip) }
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 15))
                .frame(width: 30, height: 30)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(clip == nil)
        .opacity(clip == nil ? 0.35 : 1)
        .help(clip.map { "\(hint): \($0.name)" } ?? "No \(hint.lowercased())")
        .accessibilityLabel(label)
    }

    /// A solid text-colour fill with dark ink, as on Practice.
    private var playButton: some View {
        Button {
            controller.togglePlayPause()
        } label: {
            Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 14))
                .foregroundStyle(onAccent)
                .frame(width: 34, height: 34)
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
            Image(systemName: "repeat")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(controller.isLoopOn ? AnyShapeStyle(onAccent) : AnyShapeStyle(.primary))
                .frame(width: 28, height: 28)
                .background { if controller.isLoopOn { Circle().fill(.tint) } }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help("Loop on or off (L)")
        .accessibilityLabel("Loop")
        .accessibilityAddTraits(controller.isLoopOn ? .isSelected : [])
    }

    private var expandButton: some View {
        Button {
            miniSwitch.toggle(open: openWindow, dismiss: dismissWindow)
        } label: {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 28)
                .modifier(ButtonGlass())
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help("Open the full window (\u{2318}3)")
        .accessibilityLabel("Open the full window")
    }
}

// MARK: - Previews

private let previewPalette = ArtworkPalette(cover: OKLCH(red: 0.18, green: 0.42, blue: 0.45))

@MainActor
private func miniPreview(palette: ArtworkPalette? = previewPalette, loop: Bool = true, rate: Double = 0.75, resuming: Bool = false) -> some View {
    let container = try! AppSchema.inMemoryContainer()
    let context = container.mainContext
    let song = SavedSong.save(
        songID: "1", title: "Harbour Lights", artistName: "Mara Ellis",
        artworkData: nil, speed: 0.75, in: context
    )
    SongMarker.add(to: song, name: "Intro riff", startTime: 0, endTime: 24, in: context)
    let chorus = SongMarker.add(to: song, name: "Chorus", startTime: 62, endTime: 96, in: context)
    SongMarker.add(to: song, name: "Solo", startTime: 142, endTime: 170, in: context)
    let controller = PlaybackController()
    #if DEBUG
    controller.sampleDuration = 260
    #endif
    controller.playbackRate = rate
    if loop {
        controller.toggleLoop()
        controller.loop(only: chorus)
    }
    controller.seek(to: 80)
    #if DEBUG
    if resuming {
        controller.showResuming(.init(
            songID: "1", title: "Harbour Lights", artistName: "Mara Ellis",
            ground: palette?.ground
        ))
    }
    #endif
    return MiniPlayerView(
        controller: controller,
        track: resuming ? nil : .init(id: "1", title: "Harbour Lights", artistName: "Mara Ellis", palette: palette)
    )
    .padding(24)
    .environment(MiniPlayerSwitch())
    .modelContainer(container)
}

#Preview("Looping a clip", traits: .fixedLayout(width: 500, height: 168)) {
    miniPreview()
}

#Preview("Loop off", traits: .fixedLayout(width: 500, height: 168)) {
    miniPreview(loop: false, rate: 1.0)
}

#Preview("No palette", traits: .fixedLayout(width: 500, height: 168)) {
    miniPreview(palette: nil)
}

#Preview("Restoring", traits: .fixedLayout(width: 500, height: 168)) {
    miniPreview(resuming: true)
}
#endif
