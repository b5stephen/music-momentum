//
//  PlaybackController+Surfaces.swift
//  MusicMomentum
//

import SwiftData

/// What the Mac's mini player, menu bar and menus ask of the controller, so they
/// share the lane's rules rather than each restating them.
extension PlaybackController {
    /// The lane's click rule, for every surface that lists markers: with the
    /// loop on, narrow it to this clip, or with `chaining` add it to the chain
    /// or take it out; otherwise only jump to its start, since only the Loop
    /// button turns looping on.
    func choose(_ marker: SongMarker, chaining: Bool = false) {
        guard isLoopOn, marker.isClip else {
            jump(to: marker)
            return
        }
        if chaining {
            toggleLoop(for: marker)
        } else {
            loop(only: marker)
        }
    }

    /// The clip the previous or next button goes to, if there is one.
    func clip(_ direction: ClipStep.Direction, in clips: [SongMarker]) -> SongMarker? {
        let index = ClipStep.target(
            starts: clips.map(\.startTime),
            loop: loop?.ranges ?? [],
            playhead: playbackTime,
            direction: direction
        )
        return index.map { clips[$0] }
    }

    /// ±5% for the speed keys and menu items, landing on the 5% grid.
    func stepSpeed(up: Bool) {
        let range = SpeedKnobGeometry.minPercent...SpeedKnobGeometry.maxPercent
        playbackRate = Double(SpeedInput.stepped(from: speedPercent, up: up, in: range)) / 100
    }

    /// ±1% for ⌥↑ and ⌥↓, the knob's finest detent.
    func nudgeSpeed(up: Bool) {
        setSpeed(percent: speedPercent + (up ? 1 : -1))
    }

    /// A whole percent, clamped to the knob's range, for the presets.
    func setSpeed(percent: Int) {
        let clamped = min(max(percent, SpeedKnobGeometry.minPercent), SpeedKnobGeometry.maxPercent)
        let rate = Double(clamped) / 100
        if rate != playbackRate { playbackRate = rate }
    }

    /// What `surfaceActions` is built from, so a surface hands the menus new
    /// actions whenever one of its flags or the clips its 1-9 keys reach change.
    struct SurfaceActionsState: Equatable {
        var songID: String?
        var hasDuration: Bool
        var isPlaying: Bool
        var isLoopOn: Bool
        var canSaveSpeed: Bool
        var speedPercent: Int
        var savedSpeedPercent: Int?
        var clips: [PersistentIdentifier]
        var clipNames: [String]
    }

    func surfaceActionsState(savedSong: SavedSong?, songID: String?) -> SurfaceActionsState {
        let clips = savedSong?.sortedClips ?? []
        let percent = speedPercent
        return SurfaceActionsState(
            songID: songID,
            hasDuration: duration != nil,
            isPlaying: isPlaying,
            isLoopOn: isLoopOn,
            canSaveSpeed: songID != nil && savedSong?.percent != percent,
            speedPercent: percent,
            savedSpeedPercent: savedSong?.percent,
            clips: clips.map(\.persistentModelID),
            clipNames: clips.prefix(9).map(\.name)
        )
    }

    /// What the menus can ask of a surface with no lane: the mini player, or
    /// Lists' player bar. Anything that needs Practice's screen (marking,
    /// zooming, A·B) stays off.
    func surfaceActions(
        savedSong: SavedSong?,
        hasTrack: Bool,
        leavesKeysToList: Bool = false,
        editSpeed: @escaping @MainActor () -> Void
    ) -> PracticeActions {
        let clips = savedSong?.sortedClips ?? []
        let percent = speedPercent
        return PracticeActions(
            hasSong: hasTrack,
            hasDuration: duration != nil,
            isPlaying: isPlaying,
            isLoopOn: isLoopOn,
            canSaveSpeed: hasTrack && savedSong?.percent != percent,
            speedPercent: percent,
            savedSpeedPercent: savedSong?.percent,
            canEditSpeed: true,
            canMark: false,
            clipNames: clips.prefix(9).map(\.name),
            leavesKeysToList: leavesKeysToList,
            playPause: { [self] in togglePlayPause() },
            skip: { [self] in skip(by: $0) },
            restart: { [self] in restart() },
            toggleLoop: { [self] in toggleLoop() },
            stepSpeed: { [self] in stepSpeed(up: $0) },
            nudgeSpeed: { [self] in nudgeSpeed(up: $0) },
            setSpeed: { [self] in setSpeed(percent: $0) },
            editSpeed: editSpeed,
            saveSpeed: { [self] in saveCurrentSong() },
            loopClip: { [self] number in
                guard clips.indices.contains(number - 1) else { return }
                choose(clips[number - 1])
            }
        )
    }

    var speedPercent: Int { Int((playbackRate * 100).rounded()) }

    /// What's looping, by name, for a surface's caption: "Looping Chorus ·
    /// 0:34", or "Loop off".
    func loopCaption(clips: [SongMarker]) -> String {
        if case .scratch(let range) = loop {
            return LoopCaption.text(isOn: true, clips: [.init(name: "A\u{2013}B", length: range.upperBound - range.lowerBound)])
        }
        let looping: [LoopCaption.Clip] = (loop?.segments ?? []).map { segment in
            .init(name: clips.first { $0.persistentModelID == segment.markerID }?.name, length: segment.end - segment.start)
        }
        return LoopCaption.text(isOn: isLoopOn, clips: looping)
    }
}
