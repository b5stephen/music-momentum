//
//  PracticeView+Mac.swift
//  MusicMomentum
//

#if os(macOS)
import AppKit
import SwiftData
import SwiftUI

/// Practice on the Mac: the song and its transport on the left, the knob on
/// the right, the timeline across the full width beneath. No panels, dividers
/// or cards; space separates things.
extension PracticeView {
    func macLoadedSong(_ track: Track, size: CGSize) -> some View {
        let layout = MacPracticeLayout(size: size)
        return VStack(spacing: layout.sectionGap) {
            HStack(alignment: .center, spacing: layout.heroGap) {
                macSongColumn(track, layout: layout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                macKnobColumn(layout)
            }
            macTimeline(controlGap: layout.timelineControlGap)
        }
        .padding(.horizontal, layout.sideMargin)
        .padding(.top, 4)
        .padding(.bottom, layout.bottomMargin)
        .frame(maxWidth: 1392)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Lists' bar

    /// Lists' player bar, expanded: the song and its Save over Practice's
    /// timeline, the transport under it and the knob beside them. A narrow
    /// window trades the knob for the speed chip.
    func macBar(_ track: Track) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 24) {
                macBarColumn(track, showsChip: false)
                    .frame(minWidth: 400, idealWidth: 400, maxWidth: .infinity)
                VStack(spacing: 12) {
                    SpeedWheelPicker(
                        speed: $controller.playbackRate,
                        savedSpeed: savedSong?.speed,
                        diameter: 185,
                        editRequest: speedEditRequest
                    )
                    VolumeSlider(tint: track.palette?.foreground, hidesWhenFixed: true)
                        .frame(width: 200)
                        .help("System volume")
                }
                .frame(width: 220)
            }
            // An overlay, since the bar measures this at its ideal height,
            // where a rule in the stack would shrink to a stub.
            .overlay(alignment: .trailing) {
                Rectangle()
                    .fill(.primary.opacity(0.14))
                    .frame(width: 1)
                    .padding(.trailing, 220 + 12)
            }
            macBarColumn(track, showsChip: true)
        }
    }

    private func macBarColumn(_ track: Track, showsChip: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                cover(track, side: 44, radius: 7)
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 17, weight: .bold))
                        .lineLimit(1)
                        .help(track.title)
                    Text(track.artistName)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
                if showsSavePrompt { macSaveButton }
            }
            .animation(.snappy(duration: 0.2), value: showsSavePrompt)
            // Clear of the bar's chevron, which sits over the knob's column
            // when there is one.
            .padding(.trailing, showsChip ? 40 : 0)
            macTimeline(controlGap: 10)
            HStack(spacing: 16) {
                macTransport
                if showsChip {
                    SpeedChip(controller: controller, savedSpeed: savedSong?.speed, palette: track.palette, editRequest: speedEditRequest)
                        .fixedSize()
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Song

    private func macSongColumn(_ track: Track, layout: MacPracticeLayout) -> some View {
        VStack(alignment: .leading, spacing: layout.columnGap) {
            HStack(spacing: 22) {
                cover(track, side: layout.coverSide, radius: 10)
                    .shadow(color: .black.opacity(0.45), radius: 22, y: 9)
                macTitleBlock(track, layout: layout)
            }
            macTransport
        }
    }

    private func macTitleBlock(_ track: Track, layout: MacPracticeLayout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(track.title)
                .font(.system(size: layout.titleSize, weight: .bold))
                .tracking(-0.02 * layout.titleSize)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .help(track.title)
            Text(macSubtitle(track))
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.top, 4)
            // Held at the prompt's height, so it appearing never moves the title.
            ZStack(alignment: .leading) {
                Color.clear
                if showsSavePrompt { macSaveButton }
            }
            .frame(height: Self.macControlHeight)
            .padding(.top, 14)
            .animation(.snappy(duration: 0.2), value: showsSavePrompt)
        }
    }

    private func macSubtitle(_ track: Track) -> String {
        guard let album = track.albumTitle, !album.isEmpty else { return track.artistName }
        return "\(track.artistName) \u{2014} \(album)"
    }

    private static let macControlHeight: CGFloat = 30

    private var macSaveButton: some View {
        let percent = Int((controller.playbackRate * 100).rounded())
        let title = switch (hasLoopToSave, isSpeedSaved) {
        case (true, false): "Save Loop and \(percent)%"
        case (true, true): "Save Loop"
        default: "Save at \(percent)%"
        }
        return Button {
            savePending()
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .padding(.horizontal, 14)
                .frame(height: Self.macControlHeight)
                .modifier(ButtonGlass())
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
        .help(hasLoopToSave ? "Save the A–B loop and name it (\u{2318}S)" : "Save this speed for the song (\u{2318}S)")
        .accessibilityLabel(hasLoopToSave ? title : savedSong != nil ? "Update saved speed to \(percent)%" : "Save at \(percent)%")
    }

    // MARK: - Transport

    private var macTransport: some View {
        HStack(spacing: 6) {
            macSkipButton("gobackward", glyph: 21, side: 40, label: controller.isLoopOn ? "Restart loop" : "Restart", hint: "Restart (\u{2318}\u{2190})") {
                controller.restart()
            }
            macSkipButton("gobackward.10", glyph: 27, side: 44, label: "Back 10 seconds", hint: "Back 10 seconds (\u{2190})") {
                controller.skip(by: -10)
            }
            macPlayButton
            macSkipButton("goforward.10", glyph: 27, side: 44, label: "Forward 10 seconds", hint: "Forward 10 seconds (\u{2192})") {
                controller.skip(by: 10)
            }
            Rectangle()
                .fill(.primary.opacity(0.14))
                .frame(width: 1, height: 22)
                .padding(.horizontal, 8)
                .accessibilityHidden(true)
            macLoopButton
        }
    }

    private func macSkipButton(
        _ systemImage: String, glyph: CGFloat, side: CGFloat, label: String, hint: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: glyph, weight: .regular))
                .frame(width: side, height: side)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(hint)
        .accessibilityLabel(label)
    }

    /// A solid text-colour fill with dark ink: the one control that is always
    /// "on", and the largest.
    private var macPlayButton: some View {
        Button {
            controller.togglePlayPause()
        } label: {
            Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 22))
                .foregroundStyle(onAccent)
                .frame(width: 54, height: 54)
                .background(Circle().fill(.tint))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .help("Play or pause (Space)")
        .accessibilityLabel(controller.isPlaying ? "Pause" : "Play")
    }

    /// Solid when on, a bare glyph when off, so looping is the state that shouts.
    private var macLoopButton: some View {
        Button {
            controller.toggleLoop()
        } label: {
            Image(systemName: "repeat")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(controller.isLoopOn ? AnyShapeStyle(onAccent) : AnyShapeStyle(.primary))
                .frame(width: 40, height: 40)
                .background { if controller.isLoopOn { Circle().fill(.tint) } }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help("Loop on or off (L)")
        .accessibilityLabel("Loop")
        .accessibilityValue(loopDescription)
        .accessibilityAddTraits(controller.isLoopOn ? .isSelected : [])
    }

    // MARK: - Knob

    private func macKnobColumn(_ layout: MacPracticeLayout) -> some View {
        VStack(spacing: 10) {
            SpeedWheelPicker(
                speed: $controller.playbackRate,
                savedSpeed: savedSong?.speed,
                diameter: layout.knobDiameter,
                editRequest: speedEditRequest
            )
            VolumeSlider(tint: track?.palette?.foreground, hidesWhenFixed: true)
                .frame(width: layout.volumeWidth)
                .help("System volume")
        }
    }

    // MARK: - Timeline

    private func macTimeline(controlGap: CGFloat) -> some View {
        VStack(spacing: controlGap) {
            HStack(spacing: 10) {
                macLoopMenu
                Spacer(minLength: 0)
                if isZoomOffered {
                    TimelineZoomControls(
                        viewport: timelineViewport, duration: controller.duration ?? 0,
                        zoomOut: macZoomOut, fit: macZoomToFit, zoomIn: macZoomIn
                    )
                    .transition(.opacity)
                }
                macABButton
                    .fixedSize()
                macMarkButton
                    .fixedSize()
            }
            .frame(minHeight: Self.macControlHeight)
            .animation(.easeOut(duration: 0.2), value: isZoomOffered)

            PlaybackScrubber(
                position: controller.playbackTime,
                duration: controller.duration,
                markers: scrubberMarkers,
                pointNameDuration: 3 * controller.playbackRate,
                onScrub: { _ in controller.isScrubbing = true },
                isLoopOn: controller.isLoopOn,
                laneActions: macLaneActions,
                renaming: $macRenaming,
                justMarked: justMarked?.id,
                viewport: $timelineViewport,
                onZoomNeeded: { isZoomOffered = $0 },
                onCommit: { controller.endScrub(at: $0) }
            )
        }
        .onChange(of: track?.id) {
            timelineViewport.fit()
            macRenaming = nil
        }
        // Six seconds, counted again once the pointer leaves the bubble, as a
        // notification waits while it's hovered.
        .task(id: BubbleTimer(mark: justMarked, held: isJustMarkedHeld)) {
            guard justMarked != nil, !isJustMarkedHeld else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { justMarked = nil }
        }
        .onChange(of: justMarked == nil) { _, gone in
            if gone { isJustMarkedHeld = false }
        }
        .onChange(of: controller.playbackTime) { old, new in
            guard let duration = controller.duration else { return }
            timelineViewport.follow(playhead: new, previous: old, duration: duration)
        }
        .onChange(of: controller.loop) { _, loop in
            guard let duration = controller.duration, let range = Self.macSpan(of: loop) else { return }
            timelineViewport.reveal(range, duration: duration)
        }
    }

    /// From the first clip's start to the last one's end; `nil` for the whole
    /// song or no loop.
    private static func macSpan(of loop: Loop?) -> ClosedRange<TimeInterval>? {
        let ranges = loop?.ranges ?? []
        guard let first = ranges.map(\.lowerBound).min(), let last = ranges.map(\.upperBound).max() else { return nil }
        return first...max(first, last)
    }

    // MARK: Zoom

    func withMacZoom(_ actions: PracticeActions) -> PracticeActions {
        var actions = actions
        actions.canZoomIn = controller.duration.map { timelineViewport.canZoomIn(duration: $0) } ?? false
        actions.canZoomOut = timelineViewport.isZoomed
        actions.zoomIn = macZoomIn
        actions.zoomOut = macZoomOut
        actions.zoomToFit = macZoomToFit
        return actions
    }

    /// Zooming for the menu and keys, around the playhead as the buttons do.
    func macZoomIn() { macZoom(by: TimelineViewport.step) }
    func macZoomOut() { macZoom(by: 1 / TimelineViewport.step) }
    func macZoomToFit() { timelineViewport.fit() }

    private func macZoom(by factor: Double) {
        guard let duration = controller.duration else { return }
        timelineViewport.zoom(by: factor, around: controller.playbackTime, duration: duration)
    }

    // MARK: Marker keys

    /// What Return and ⌥Return act on: the point Mark just made, else
    /// whatever the playhead is in, a loop or a point's section.
    private var macKeyTarget: SongMarker? {
        if let justMarked, let marker = marker(for: justMarked.id) { return marker }
        let markers = savedSong?.markers ?? []
        return SectionSpan.innermost(
            at: controller.playbackTime,
            among: markers.map { (start: $0.startTime, end: $0.endTime) }
        ).map { markers[$0] }
    }

    func withMacMarkerKeys(_ actions: PracticeActions) -> PracticeActions {
        var actions = actions
        actions.canRenameMarker = macKeyTarget != nil
        actions.renameMarker = {
            guard let marker = macKeyTarget else { return }
            macReveal(marker)
            macRenaming = marker.persistentModelID
        }
        actions.editMarkerTimes = {
            guard let marker = macKeyTarget else { return }
            edit(marker)
        }
        return actions
    }

    private func macReveal(_ marker: SongMarker) {
        guard let duration = controller.duration else { return }
        timelineViewport.reveal(marker.startTime...marker.startTime, duration: duration)
    }

    /// The lane hands back ids, never models: a menu can be open while the
    /// store changes under it.
    private var macLaneActions: MarkerLaneActions {
        MarkerLaneActions(
            clip: { macChoose($0.id, chaining: $1) },
            point: { macChoose($0.id, chaining: false) },
            jump: { scrubberMarker in
                if scrubberMarker.scratch != nil {
                    controller.seek(to: scrubberMarker.start)
                } else if let marker = marker(for: scrubberMarker.id) {
                    controller.jump(to: marker)
                }
            },
            rename: { scrubberMarker, name in
                guard let marker = marker(for: scrubberMarker.id) else { return }
                if justMarked?.id == marker.persistentModelID { justMarked = nil }
                // A blank name would become "Loop 3"; renaming keeps the old one.
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                update(marker, name: trimmed.isEmpty ? marker.name : trimmed, start: marker.startTime, end: marker.endTime)
            },
            editTimes: { scrubberMarker in
                if scrubberMarker.scratch != nil {
                    editABTimes()
                } else if let marker = marker(for: scrubberMarker.id) {
                    edit(marker)
                }
            },
            delete: { if let marker = marker(for: $0.id) { delete(marker) } },
            createClip: { name, start, end in addMarker(name: name, start: start, end: end) },
            trimming: { scrubberMarker, start, end in
                if scrubberMarker.scratch != nil {
                    controller.reshapeAB(start: start, end: end)
                    return
                }
                guard let id = scrubberMarker.id as? PersistentIdentifier else { return }
                controller.reshapeLoop(for: id, start: start, end: end)
            },
            trimmed: { scrubberMarker, start, end in
                if scrubberMarker.scratch != nil {
                    controller.reshapeAB(start: start, end: end)
                    return
                }
                guard let marker = marker(for: scrubberMarker.id) else { return }
                marker.set(name: marker.name, start: start, end: end)
                try? modelContext.save()
                // Not `controller.markerChanged`, which seeks into the loop
                // when the playhead is outside it.
                controller.reshapeLoop(for: marker.persistentModelID, start: marker.startTime, end: marker.endTime ?? end)
            },
            startAB: { controller.startAB(at: $0.start) },
            saveAB: saveABLoop,
            discardAB: { controller.discardAB() },
            undoMark: { if let id = justMarked?.id, let marker = marker(for: id) { undoJustMarked(marker) } },
            holdJustMarked: { isJustMarkedHeld = $0 }
        )
    }

    private func macChoose(_ id: AnyHashable, chaining: Bool) {
        if id == Self.abLaneID, case .closed(let range) = controller.ab {
            if controller.isLoopOn { controller.loopAB() } else { controller.seek(to: range.lowerBound) }
            return
        }
        guard let marker = marker(for: id) else { return }
        controller.choose(marker, chaining: chaining)
    }

    private var macLoopMenu: some View {
        LoopScopeMenu(controller: controller, markers: savedSong?.sortedMarkers ?? [], chevronSize: 9) {
            macLoopLabel
        }
        // In the bar's narrow window the caption truncates, so A·B and Mark
        // keep their size beside it.
        .fixedSize(horizontal: !isBar, vertical: false)
        .accessibilityValue(loopDescription)
    }

    @ViewBuilder
    private var macLoopLabel: some View {
        if let (name, detail) = macABText {
            HStack(spacing: 10) {
                Text(name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(detail)
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } else if let loop = controller.loop {
            let (name, detail) = macLoopText(loop)
            HStack(spacing: 10) {
                Text(name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                if let detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        } else {
            Text("Loop off")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary.opacity(0.7))
        }
    }

    /// What the header says while A·B is under way, with the keys that
    /// finish it, since the button beside it only says "B".
    private var macABText: (name: String, detail: String)? {
        switch (controller.ab, controller.loop) {
        case (.started(let a), _):
            return ("A at \(PlaybackScrubber.timeLabel(a))", "A or B sets B here \u{00B7} Esc cancels")
        case (.closed(let range), .scratch?):
            return ("Looping A\u{2013}B", "\(macRange(range)), not saved")
        case (.closed(let range), nil):
            return ("Loop off", "A\u{2013}B \(macRange(range)), not saved \u{00B7} L loops it")
        default:
            return nil
        }
    }

    private func macRange(_ range: Range<TimeInterval>) -> String {
        "\(PlaybackScrubber.timeLabel(range.lowerBound)) \u{2013} \(PlaybackScrubber.timeLabel(range.upperBound)) \u{00B7} \(PlaybackScrubber.lengthLabel(range.upperBound - range.lowerBound))"
    }

    /// Beside Mark, since both are pressed on the beat and both draw into the
    /// lane under them; the transport stays playback and Loop.
    private var macABButton: some View {
        let isSet = controller.ab != nil
        let isWaitingForB = if case .started = controller.ab { true } else { false }
        return Button { controller.pressAB() } label: {
            Text(isWaitingForB ? "B" : "A\u{00B7}B")
                .font(.system(size: 13, weight: .heavy))
                .tracking(0.26)
                .foregroundStyle(isSet ? AnyShapeStyle(onAccent) : AnyShapeStyle(Color.primary))
                .padding(.horizontal, 14)
                .frame(minWidth: 52)
                .frame(height: 32)
                .background { if isSet { Capsule().fill(.tint) } }
                .modifier(ButtonGlass())
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .disabled(controller.duration == nil)
        .help(isWaitingForB ? "Set the loop's end here (A or B)" : isSet ? "Start a new A–B loop here (A) \u{00B7} Esc discards this one" : "Start an A–B loop here (A)")
        .accessibilityLabel(abLabel)
    }

    /// What's looping, and its range and length: a single clip's range, a
    /// chain's total, the whole song's duration.
    private func macLoopText(_ loop: Loop) -> (name: String, detail: String?) {
        let segments = loop.segments
        switch segments.count {
        case 0:
            return ("Looping whole song", controller.duration.map(PlaybackScrubber.timeLabel))
        case 1:
            let segment = segments[0]
            let range = "\(PlaybackScrubber.timeLabel(segment.start)) \u{2013} \(PlaybackScrubber.timeLabel(segment.end))"
            let length = PlaybackScrubber.lengthLabel(segment.end - segment.start)
            let name = marker(for: segment.markerID)?.name
            return (name.map { "Looping \($0)" } ?? "Looping a single loop", "\(range) \u{00B7} \(length)")
        default:
            let total = segments.reduce(0) { $0 + ($1.end - $1.start) }
            return ("Chaining \(segments.count) loops", PlaybackScrubber.lengthLabel(total))
        }
    }

    /// A split button, as a Mac pull-down with a default action is: the
    /// main part marks, the chevron offers Mark and Edit…, which was only
    /// in the menu bar before and went unfound.
    private var macMarkButton: some View {
        HStack(spacing: 0) {
            Button(action: mark) {
                HStack(spacing: 6) {
                    MarkGlyph()
                        .frame(width: 13, height: 13)
                    Text("Mark")
                }
                .padding(.leading, 14)
                .padding(.trailing, 10)
                .frame(height: 32)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Mark this point (M) \u{00B7} \u{21E7}M to mark and edit")
            .accessibilityLabel("Mark this point")

            Rectangle()
                .fill(.primary.opacity(0.2))
                .frame(width: 1, height: 16)

            Menu {
                // No key equivalents here: the menu bar's Markers menu owns M and ⇧M.
                Button("Mark", action: mark)
                Button("Mark and Edit\u{2026}", action: markAndEdit)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.leading, 7)
                    .padding(.trailing, 10)
                    .frame(height: 32)
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .fixedSize()
            .help("More ways to mark")
            .accessibilityLabel("Mark options")
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Color.primary)
        .modifier(ButtonGlass())
        .overlay {
            if justMarked != nil {
                Capsule().fill(.primary.opacity(0.12)).allowsHitTesting(false)
                Capsule().strokeBorder(.primary.opacity(0.45), lineWidth: 1).allowsHitTesting(false)
            }
        }
        .disabled(controller.duration == nil)
    }
}

private struct BubbleTimer: Equatable {
    var mark: PracticeView.JustMarked?
    var held: Bool
}

// MARK: - Previews

private let macCoverPalette = ArtworkPalette(cover: OKLCH(red: 0.18, green: 0.42, blue: 0.45))

@MainActor
private func macPreview(
    palette: ArtworkPalette? = macCoverPalette,
    markers: Bool = true,
    rate: Double = 0.6,
    loopOn: Bool = false,
    title: String = "Slow Burn Avenue",
    ab: ABPreview? = nil
) -> some View {
    let container = try! AppSchema.inMemoryContainer()
    let context = container.mainContext
    let song = SavedSong.save(
        songID: "1", title: title, artistName: "The Kettle Lines",
        artworkData: nil, speed: 0.6, in: context
    )
    if markers {
        SongMarker.add(to: song, name: "Intro", startTime: 0, endTime: 22, in: context)
        SongMarker.add(to: song, name: "Solo", startTime: 96, endTime: 112, in: context)
        SongMarker.add(to: song, name: "Verse 2", startTime: 150, endTime: nil, in: context)
    }
    let controller = PlaybackController()
    controller.playbackRate = rate
    if loopOn { controller.toggleLoop() }
    ab?.apply(to: controller)
    return PracticeView(
        controller: controller,
        previewTrack: .init(
            id: "1", title: title, artistName: "The Kettle Lines", albumTitle: "Low Light Hours", palette: palette
        )
    )
    .modelContainer(container)
}

#Preview("Mac wide", traits: .fixedLayout(width: 1000, height: 740)) {
    macPreview()
}

#Preview("Mac wide, no markers", traits: .fixedLayout(width: 1000, height: 740)) {
    macPreview(markers: false)
}

#Preview("Mac wide, speed unsaved, loop on", traits: .fixedLayout(width: 1000, height: 740)) {
    macPreview(rate: 0.72, loopOn: true)
}

#Preview("Mac wide, no palette", traits: .fixedLayout(width: 1000, height: 740)) {
    macPreview(palette: nil, rate: 0.72)
}

#Preview("Mac A·B, A set", traits: .fixedLayout(width: 1000, height: 740)) {
    macPreview(ab: .started)
}

#Preview("Mac A·B, looping, not saved", traits: .fixedLayout(width: 1000, height: 740)) {
    macPreview(rate: 0.7, ab: .looping)
}

#Preview("Mac A·B, loop off", traits: .fixedLayout(width: 1000, height: 740)) {
    macPreview(ab: .ghost)
}

#Preview("Mac compact", traits: .fixedLayout(width: 720, height: 600)) {
    macPreview()
}

#Preview("Mac compact, no markers", traits: .fixedLayout(width: 720, height: 600)) {
    macPreview(markers: false)
}

#Preview("Mac compact, speed unsaved, loop on", traits: .fixedLayout(width: 720, height: 600)) {
    macPreview(rate: 0.72, loopOn: true, title: "Don't Dream It's Over (2010 Remaster)")
}

#Preview("Mac compact, no palette", traits: .fixedLayout(width: 720, height: 600)) {
    macPreview(palette: nil)
}
#endif
