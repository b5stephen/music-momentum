//
//  PlaybackController.swift
//  MusicMomentum
//

import Foundation
import MusicKit
import Observation
import SwiftData

/// Wraps `ApplicationMusicPlayer`; the only thing in the app that talks to it.
@MainActor
@Observable
final class PlaybackController {
    static let speedRange: ClosedRange<Double> = 0.3...1.0

    private let player = ApplicationMusicPlayer.shared
    private let playerBox = MusicPlayerBox(player: ApplicationMusicPlayer.shared)
    private var modelContext: ModelContext?

    /// Stops `playbackRate`'s `didSet` poking the player mid-load.
    private var isLoadingSavedSpeed = false

    var selectedSong: Song?
    /// Last launch's song while it's looked up, so the screens can show it
    /// coming, in its colours, rather than "nothing loaded". Set before the
    /// first frame: a window that opened grey or white and then turned to the
    /// cover's colours read as a flash.
    private(set) var resuming: LastLoadedSong.Stored?
    /// Mirrored: read straight off `player.state` (`Observable` since iOS
    /// 26.4), the marker sheet's button was left showing Pause after the song
    /// stopped. The status stream and the ticker both refresh it, so it still
    /// follows playback started or stopped from outside the app.
    private(set) var isPlaying = false
    var authorizationStatus: MusicAuthorization.Status = MusicAuthorization.currentStatus

    /// MusicKit publishes no change signal for the playhead, so it's polled.
    private var tickObservation: Task<Void, Never>?

    private(set) var playbackTime: TimeInterval = 0
    var duration: TimeInterval? {
        #if DEBUG
        if selectedSong == nil, let sampleDuration { return sampleDuration }
        #endif
        return selectedSong?.duration
    }
    #if DEBUG
    /// The loaded `SampleSong`'s length, so it can be marked up.
    var sampleDuration: TimeInterval?

    /// For previews of launch, which never finish restoring.
    func showResuming(_ last: LastLoadedSong.Stored) {
        resuming = last
    }
    #endif
    /// Suspends the ticker so the thumb doesn't fight the playhead.
    var isScrubbing = false
    /// A queue that has been prepared but never played drops any
    /// `playbackTime` written to it and starts at the top.
    private var hasPlayed = false
    /// A seek asked for before `hasPlayed`, re-applied once it will stick.
    private var pendingStart: TimeInterval?
    /// For a moment after a seek the player still reports the *old* position,
    /// which would yank the bar back to where the user just dragged from.
    private var lastSeek: ContinuousClock.Instant?

    /// `nil` when the loop button is off. The button turns looping on and
    /// off and the pills reshape the scope while it runs; A·B is the one
    /// other way in, since its second press is the point of it.
    private(set) var loop: Loop?
    /// The A·B loop being caught or kept. Choosing another loop leaves it be,
    /// as a ghost to come back to: only discarding, saving or a new song
    /// clears it.
    private(set) var ab: ABLoop?
    /// Which segment of a clip chain the playhead was last inside. `nil` after
    /// a jump or scrub: the ticker waits until it plays back into the chain.
    private var loopIndex: Int?
    /// The clip open in the marker sheet, looped in place of `loop` while the
    /// sheet's own Loop is on. `loop` is left alone underneath, so Practice's
    /// loop is as it was when the sheet closes.
    private(set) var draftLoop: Range<TimeInterval>?

    var playbackRate: Double = 1.0 {
        didSet {
            guard !isLoadingSavedSpeed else { return }
            // Assigning `playbackRate` on a paused player starts it.
            if isPlaying {
                applyRateIfPossible()
            }
        }
    }

    var errorMessage: String?
    /// Set when the player silently refuses the requested rate.
    var rateWarning: String?

    // MARK: - Setup

    /// Kept out of `init` so the class stays easy to preview.
    func configure(modelContext: ModelContext) {
        self.modelContext = modelContext
        refreshIsPlaying()
        readPlaybackTime()
        startTicking()
        startObservingStatus()
        if selectedSong == nil, authorizationStatus == .authorized, let last = LastLoadedSong.stored() {
            resuming = last
            Task { await restore(last) }
        }
    }

    /// Resuming from the lock screen or Control Centre bypasses `play()`, and
    /// the player always resumes at full speed, so the rate is re-applied on
    /// every start. The background audio mode is what keeps this running while
    /// the phone is locked.
    private var statusObservation: Task<Void, Never>?

    private func startObservingStatus() {
        guard statusObservation == nil else { return }
        statusObservation = Task { [weak self] in
            let statuses = Observations { @MainActor in ApplicationMusicPlayer.shared.state.playbackStatus }
            for await status in statuses {
                guard let self else { return }
                self.refreshIsPlaying()
                guard status == .playing, self.selectedSong != nil,
                      abs(Double(self.player.state.playbackRate) - self.playbackRate) > 0.01
                else { continue }
                self.applyRateIfPossible()
                try? await Task.sleep(for: .milliseconds(300))
                self.verifyRateStuck()
            }
        }
    }

    /// Never prompts for access: an app that hasn't been authorised comes up
    /// empty and waits for the user to reach for the library. Failing is
    /// quiet: the user didn't ask for this song, so an empty screen is the
    /// whole answer. A song that's gone is forgotten; a lookup that merely
    /// failed keeps it for next time.
    private func restore(_ last: LastLoadedSong.Stored) async {
        defer { resuming = nil }
        let generation = beginLoad()
        do {
            // Only the very song saved: one merely matching it may be
            // another album's.
            let saved = modelContext.flatMap { SavedSong.find(songID: last.songID, in: $0) }
            let song = if let saved {
                try await SongLookup.song(saved: saved)
            } else {
                try await SongLookup.song(libraryID: last.songID, catalogID: last.catalogID)
            }
            // A song the user picked meanwhile wins, and is what
            // `LastLoadedSong` now holds, so it mustn't be forgotten either.
            guard generation == loadGeneration else { return }
            guard let song else {
                LastLoadedSong.forget()
                return
            }
            await queue(song, generation: generation)
            if generation == loadGeneration, errorMessage != nil {
                selectedSong = nil
                errorMessage = nil
                // Or the empty screen's knob shows the failed song's speed.
                isLoadingSavedSpeed = true
                playbackRate = 1.0
                isLoadingSavedSpeed = false
            }
        } catch {}
    }

    /// For coming back from the background, where the ticker couldn't keep up.
    func refreshPlaybackTime() {
        readPlaybackTime()
    }

    private func startTicking() {
        guard tickObservation == nil else { return }
        tickObservation = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self else { return }
                self.refreshIsPlaying()
                guard self.isPlaying, !self.isScrubbing else { continue }
                self.readPlaybackTime()
            }
        }
    }

    private func refreshIsPlaying() {
        let playing = player.state.playbackStatus == .playing
        if playing != isPlaying { isPlaying = playing }
    }

    private func readPlaybackTime() {
        guard pendingStart == nil else { return }
        if let lastSeek {
            guard lastSeek.duration(to: .now) > .milliseconds(500) else { return }
            self.lastSeek = nil
        }
        let time = player.playbackTime
        // The player can report a hair past the end as a track wraps.
        playbackTime = max(0, min(time, duration ?? time))

        advanceChainIfNeeded()
    }

    /// Whole-song looping isn't here: that's the player's own repeat mode,
    /// which wraps seamlessly instead of up to a poll late.
    private func advanceChainIfNeeded() {
        let ranges = draftLoop.map { [$0] } ?? loop?.ranges ?? []
        guard !ranges.isEmpty else { return }

        switch Loop.step(ranges: ranges, time: playbackTime, current: loopIndex) {
        case .inside(let index):
            loopIndex = index
        case .jump(to: let index):
            // Set before the seek: a half-second clip can be swallowed whole by
            // the settling window, leaving the chain unsure where it is.
            loopIndex = index
            seek(to: ranges[index].lowerBound)
        case .wait:
            break
        }
    }

    // MARK: - Seeking

    /// Unlike `playbackRate`, assigning `playbackTime` doesn't start playback.
    func seek(to time: TimeInterval) {
        let target = max(0, min(time, duration ?? time))
        playbackTime = target
        player.playbackTime = target
        lastSeek = .now
        guard !hasPlayed else { return }
        pendingStart = target
        if isPlaying {
            Task { await applyPendingStart() }
        }
    }

    /// Forgets where the playhead was in the chain, so landing past a clip's
    /// end isn't read as "that clip just finished" and bounced back.
    private func userSeek(to time: TimeInterval) {
        loopIndex = nil
        seek(to: time)
    }

    func skip(by offset: TimeInterval) {
        userSeek(to: playbackTime + offset)
    }

    func endScrub(at time: TimeInterval) {
        userSeek(to: time)
        isScrubbing = false
    }

    /// Back to the top of what's looping: a chain's first clip, not the one
    /// the playhead is in, so the whole run is played again.
    func restart() {
        userSeek(to: draftLoop?.lowerBound ?? loop?.ranges.first?.lowerBound ?? 0)
    }

    /// Called when the user reaches for the library, never on launch, so the
    /// system prompt turns up with a reason attached.
    @discardableResult
    func requestAuthorizationIfNeeded() async -> Bool {
        if authorizationStatus != .authorized {
            authorizationStatus = await MusicAuthorization.request()
        }
        return authorizationStatus == .authorized
    }

    /// Search's own content waits for this; until then it says why it
    /// needs access, and only its button brings the system prompt up.
    var hasMusicAccess: Bool {
        #if DEBUG
        if sampleDuration != nil { return true }
        #endif
        return authorizationStatus == .authorized
    }

    var isMusicAccessUndecided: Bool { authorizationStatus == .notDetermined }

    /// Undetermined still counts: tapping the button is what brings the prompt up.
    var canUseMusic: Bool {
        #if DEBUG
        // The samples are for screenshots, where a greyed-out Add and Change
        // Song look broken; the simulator has no Apple Music to allow.
        if sampleDuration != nil { return true }
        #endif
        return authorizationStatus != .denied && authorizationStatus != .restricted
    }

    // MARK: - Playback

    /// Queues the song at its saved speed without starting it — the user hits
    /// play once the guitar is in their hands.
    func select(song: Song) async {
        await queue(song, generation: beginLoad())
    }

    /// Each pick of a song takes a number, and a load that a newer pick has
    /// overtaken drops its outcome. Replacing the queue mid-prepare makes the
    /// old `prepareToPlay()` throw MPMusicPlayerControllerErrorDomain 2
    /// ("Queue was interrupted by another queue"), which used to land as a
    /// "Couldn't load that track" banner over the song that had loaded fine.
    /// Taken before any lookup, so a slow lookup for an earlier click can't
    /// finish last and replace the later one.
    private var loadGeneration = 0

    private func beginLoad() -> Int {
        loadGeneration += 1
        return loadGeneration
    }

    private func queue(_ song: Song, generation: Int) async {
        let wasEmpty = selectedSong == nil
        selectedSong = song
        LastLoadedSong.remember(song)
        loadSavedSpeed(for: song, keepingUnsavedRate: wasEmpty)
        errorMessage = nil
        rateWarning = nil
        playbackTime = 0
        // The loop button survives a change of song, like repeat in any
        // player; its scope can't, since those clips belonged to the last track.
        ab = nil
        setLoop(loop == nil ? nil : .wholeSong)
        hasPlayed = false
        pendingStart = nil
        do {
            player.queue = [song]
            // Drilling eight bars two hundred times shouldn't shape
            // recommendations (iOS 26.4+).
            player.queue.affectsListeningHistory = false
            try await playerBox.prepareToPlay()
            guard generation == loadGeneration else { return }
            // A fresh queue doesn't carry the old one's repeat mode over.
            applyRepeatMode()
        } catch {
            let message = await Self.needsPrivacyNotice() ? Self.privacyNoticeMessage
                : "Couldn't load that track: \(error.localizedDescription)"
            guard generation == loadGeneration else { return }
            errorMessage = message
        }
    }

    /// Until Apple Music's privacy notice is accepted on this device, every
    /// load and play fails with a bare MPMusicPlayerControllerErrorDomain 6,
    /// while search and authorisation look fine. Only the Music app can show
    /// the notice, and only the subscription check names it as the cause.
    private static func needsPrivacyNotice() async -> Bool {
        do {
            _ = try await MusicSubscription.current
            return false
        } catch {
            return error as? MusicSubscription.Error == .privacyAcknowledgementRequired
        }
    }

    private static let privacyNoticeMessage =
        "Apple Music can't play until you accept its privacy notice. Open the Music app, accept it, then try again."

    /// Throws rather than setting `errorMessage`: a failed lookup leaves the
    /// player untouched, so the message belongs to the screen that asked,
    /// not to a song banner that would outlive it. A pick that a later one
    /// overtook returns false quietly, failed lookup or not, so the caller
    /// skips what it meant to do with the song: jumping to a marker or opening
    /// the editor for it would act on the newer song instead.
    func select(saved: SavedSong) async throws -> Bool {
        let generation = beginLoad()
        let song: Song?
        do {
            song = try await SongLookup.song(saved: saved)
        } catch {
            guard generation == loadGeneration else { return false }
            throw error
        }
        guard generation == loadGeneration else { return false }
        guard let song else { throw SongGoneError() }
        await queue(song, generation: generation)
        return generation == loadGeneration
    }

    func togglePlayPause() {
        if isPlaying {
            player.pause()
            refreshIsPlaying()
        } else {
            play()
        }
    }

    private func play() {
        Task {
            do {
                try await playerBox.play()
                refreshIsPlaying()
                errorMessage = nil
                hasPlayed = true
                markPracticed()
                await applyPendingStart()
                try? await Task.sleep(for: .milliseconds(300))
                applyRateIfPossible()
                verifyRateStuck()
            } catch {
                let generation = loadGeneration
                let message = await Self.needsPrivacyNotice() ? Self.privacyNoticeMessage
                    : "Couldn't resume: \(error.localizedDescription)"
                // A song picked during the check has its own outcome to show.
                guard generation == loadGeneration else { return }
                errorMessage = message
            }
        }
    }

    /// `play()` returning isn't the same as the queue entry being ready: for a
    /// moment after it the player still drops a `playbackTime` written to it.
    /// So the write is repeated until the player reads back near the target,
    /// and given up on after a second rather than fighting the user's transport.
    private func applyPendingStart() async {
        guard let target = pendingStart else { return }
        for _ in 0..<10 {
            player.playbackTime = target
            try? await Task.sleep(for: .milliseconds(100))
            if player.playbackTime >= target - 0.5 { break }
        }
        pendingStart = nil
        playbackTime = target
        lastSeek = .now
    }

    // MARK: - Markers

    /// Pauses so the song doesn't run on while the user names the marker, and
    /// returns the playhead for the editor to open at.
    func pauseForMarking() -> TimeInterval {
        if isPlaying {
            player.pause()
            refreshIsPlaying()
        }
        return playbackTime
    }

    func playFrom(_ time: TimeInterval) {
        userSeek(to: time)
        play()
    }

    /// Doesn't start or stop playback, and leaves the loop alone: jumping out
    /// of a running chain is a look around, and the chain picks the playhead
    /// up again when it plays back into a clip.
    func jump(to marker: SongMarker) {
        userSeek(to: marker.startTime)
    }

    var isLoopOn: Bool { loop != nil }

    func isLooping(_ marker: SongMarker) -> Bool {
        loop?.segments.contains { $0.markerID == marker.persistentModelID } ?? false
    }

    /// From off it loops the whole song, or the A·B loop kept from before;
    /// from on it stops whatever the scope, so one tap ends any chain. With A
    /// set it closes the loop instead, as a second A·B press would.
    func toggleLoop() {
        switch (loop, ab) {
        case (_, .started(let a)):
            closeAB(from: a, to: abPressTime)
        case (nil, .closed(let range)):
            setLoop(.scratch(range))
            if !range.contains(playbackTime) { userSeek(to: range.lowerBound) }
        case (nil, nil):
            setLoop(.wholeSong)
        default:
            setLoop(nil)
        }
    }

    // MARK: - A·B

    var isLoopingAB: Bool { loop?.isScratch == true }

    /// First press sets A, the second sets B and loops at once. A third
    /// starts again from a new A, replacing the unsaved loop: throwing it
    /// away alone was too easy by accident, so that's Discard's job (the
    /// iPhone and iPad button calls `discardAB` itself instead). Both
    /// ends land a reaction's width before the playhead, as Mark does.
    func pressAB() {
        switch ab {
        case nil:
            ab = .started(abPressTime)
            playForB()
        case .started(let a):
            closeAB(from: a, to: abPressTime)
        case .closed:
            let a = abPressTime
            discardAB()
            ab = .started(a)
            playForB()
        }
    }

    /// The second place the app starts playback by itself, after Play on
    /// Loop: B is found by listening, so setting A while paused means "play
    /// from here". Setting B doesn't: paused there, the user put it there.
    private func playForB() {
        // The sample shown before any song is picked has nothing to play.
        if !isPlaying, selectedSong != nil { play() }
    }

    /// A at a marker's start, from its menu; the playhead goes there and
    /// plays, so B is a matter of listening on.
    func startAB(at time: TimeInterval) {
        ab = .started(time)
        userSeek(to: time)
        playForB()
    }

    /// Stops the loop if it was the A·B one: there's nothing left to loop.
    func discardAB() {
        if isLoopingAB { setLoop(nil) }
        ab = nil
    }

    /// Back to the A·B loop from another one, as a click on a saved loop's
    /// bar narrows to it; like that, does nothing with the loop off.
    func loopAB() {
        guard loop != nil, case .closed(let range) = ab else { return }
        setLoop(.scratch(range))
        if !range.contains(playbackTime) { userSeek(to: range.lowerBound) }
    }

    /// An edge dragged in the Mac's lane. Like `reshapeLoop`, never seeks.
    func reshapeAB(start: TimeInterval, end: TimeInterval) {
        guard case .closed = ab, start < end else { return }
        ab = .closed(start..<end)
        guard isLoopingAB else { return }
        loop = .scratch(start..<end)
        loopIndex = (start..<end).contains(playbackTime) ? 0 : nil
    }

    /// Save Loop made `marker` from the A·B loop: it loops in its place, with
    /// no seek, or stays a plain saved loop if looping was off.
    func adoptAB(as marker: SongMarker) {
        let wasLooping = isLoopingAB
        ab = nil
        guard wasLooping, let end = marker.endTime else { return }
        setLoop(.clips([.init(markerID: marker.persistentModelID, start: marker.startTime, end: end)]))
        loopIndex = 0
    }

    /// Undoing Save Loop: back to the A·B loop, looping if it was.
    func restoreAB(_ range: Range<TimeInterval>, looping: Bool) {
        ab = .closed(range)
        if looping { setLoop(.scratch(range)) }
    }

    private var abPressTime: TimeInterval {
        MarkTiming.time(playhead: playbackTime, rate: playbackRate, isPlaying: isPlaying, duration: duration ?? playbackTime)
    }

    private func closeAB(from a: TimeInterval, to b: TimeInterval) {
        let range = ABLoop.close(from: a, to: b, duration: duration ?? max(a, b))
        ab = .closed(range)
        setLoop(.scratch(range))
        userSeek(to: range.lowerBound)
    }

    /// Does nothing with the button off: a pill tap never starts a loop.
    /// Taking the last clip out widens to the whole song rather than stopping.
    func toggleLoop(for marker: SongMarker) {
        guard let loop, let end = marker.endTime else { return }
        var segments = loop.segments
        if let existing = segments.firstIndex(where: { $0.markerID == marker.persistentModelID }) {
            segments.remove(at: existing)
        } else {
            segments.append(.init(markerID: marker.persistentModelID, start: marker.startTime, end: end))
            segments.sort { $0.start < $1.start }
        }
        setScope(segments)
    }

    /// Narrows a running loop to just this clip, dropping the rest of a
    /// chain. Like `toggleLoop(for:)`, does nothing with the button off.
    func loop(only marker: SongMarker) {
        guard loop != nil, let end = marker.endTime else { return }
        setScope([.init(markerID: marker.persistentModelID, start: marker.startTime, end: end)])
    }

    /// Widens a running loop to the whole song; does nothing with the button off.
    func loopWholeSong() {
        guard loop != nil else { return }
        setLoop(.wholeSong)
    }

    /// The one place a marker starts playback, against the rule everywhere
    /// else that choosing something never does: the user read the words
    /// "Play on Loop" before tapping. Replaces the scope rather than adding to it.
    func playOnLoop(_ marker: SongMarker) {
        guard let end = marker.endTime else { return }
        setLoop(.clips([.init(markerID: marker.persistentModelID, start: marker.startTime, end: end)]))
        seek(to: marker.startTime)
        play()
    }

    /// The Mac Lists view's play button over a song's artwork, the other
    /// exception to choosing never starting playback: the user pressed a play
    /// glyph, not a row. Double-click and Return there still only load.
    func play(saved: SavedSong) async throws -> Bool {
        guard try await select(saved: saved) else { return false }
        play()
        return true
    }

    func markerChanged(_ marker: SongMarker) {
        guard let loop else { return }
        var segments = loop.segments
        guard let index = segments.firstIndex(where: { $0.markerID == marker.persistentModelID }) else { return }
        if let end = marker.endTime {
            segments[index] = .init(markerID: marker.persistentModelID, start: marker.startTime, end: end)
            segments.sort { $0.start < $1.start }
        } else {
            segments.remove(at: index)
        }
        setScope(segments)
    }

    /// Moves a looping clip's bounds in place while it is being trimmed: no
    /// seek and no change of scope, so the player never notices. `markerChanged`
    /// would seek to the loop's first clip whenever the playhead ends up
    /// outside it, which mid-drag is a restart. Does nothing for a clip that
    /// isn't in the loop. The ticker reads `loop` on every poll, so the new
    /// bounds apply from the next one; a playhead left past the end wraps as it
    /// would at the end of any lap.
    func reshapeLoop(for id: PersistentIdentifier, start: TimeInterval, end: TimeInterval) {
        guard let loop, let index = loop.segments.firstIndex(where: { $0.markerID == id }) else { return }
        var segments = loop.segments
        segments[index] = .init(markerID: id, start: start, end: end)
        segments.sort { $0.start < $1.start }
        self.loop = .clips(segments)
        loopIndex = segments.firstIndex { playbackTime >= $0.start && playbackTime < $0.end } ?? segments.firstIndex { $0.markerID == id }
    }

    /// Loops the marker sheet's clip, or with `nil` hands back to `loop`. Like
    /// the Loop button, never starts playback; like arming a clip, moves a
    /// playhead that's outside it to its start. Moving the bounds of a running
    /// draft doesn't seek, as with `reshapeLoop`.
    func loopDraft(_ range: Range<TimeInterval>?) {
        let wasOn = draftLoop != nil
        draftLoop = range
        loopIndex = range.map { $0.contains(playbackTime) ? 0 : nil } ?? nil
        applyRepeatMode()
        if let range, !wasOn, !range.contains(playbackTime) {
            seek(to: range.lowerBound)
        }
    }

    /// Deleting the last clip in scope widens to the whole song rather than
    /// switching off, so an edit can never silently stop a loop the user turned on.
    func markerDeleted(_ marker: SongMarker) {
        guard let loop else { return }
        let segments = loop.segments.filter { $0.markerID != marker.persistentModelID }
        guard segments.count != loop.segments.count else { return }
        setScope(segments)
    }

    /// Arming a clip from outside it moves the playhead in, so the loop starts
    /// now rather than once the rest of the song has played through.
    private func setScope(_ segments: [Loop.Segment]) {
        setLoop(segments.isEmpty ? .wholeSong : .clips(segments))
        guard !segments.isEmpty,
              !segments.contains(where: { playbackTime >= $0.start && playbackTime < $0.end })
        else { return }
        seek(to: segments[0].start)
    }

    /// The one way the loop changes, so the player's repeat mode can't drift.
    private func setLoop(_ new: Loop?) {
        loop = new
        loopIndex = nil
        applyRepeatMode()
    }

    /// A clip chain needs repeat off: the ticker drives it, and a track
    /// repeating underneath would fight it.
    private func applyRepeatMode() {
        player.state.repeatMode = loop == .wholeSong && draftLoop == nil ? .one : MusicPlayer.RepeatMode.none
    }

    private func applyRateIfPossible() {
        player.state.playbackRate = Float(playbackRate)
    }

    /// Apple has toggled third-party rate control for DRM content on and off
    /// across releases, so surface a silent reset rather than pretending the
    /// slowdown worked.
    private func verifyRateStuck() {
        guard isPlaying else { return }
        let actual = Double(player.state.playbackRate)
        if abs(actual - playbackRate) > 0.01 {
            rateWarning = "This track is playing at \(Int(actual * 100))% — Apple Music didn't accept the slower speed."
        } else {
            rateWarning = nil
        }
    }

    // MARK: - Persistence

    /// `keepingUnsavedRate` is for a song chosen from the empty screen, whose
    /// knob can be turned first: an unsaved song starts at that speed rather
    /// than throwing it away. A saved song's own speed always wins.
    private func loadSavedSpeed(for song: Song, keepingUnsavedRate: Bool) {
        isLoadingSavedSpeed = true
        defer { isLoadingSavedSpeed = false }

        let saved = modelContext.flatMap { SavedSong.find(song: song, in: $0) }
        playbackRate = saved?.speed ?? (keepingUnsavedRate ? playbackRate : 1.0)
    }

    /// Only saved songs keep a practice date; playing an unsaved one leaves
    /// nothing behind.
    private func markPracticed() {
        guard let modelContext, let song = selectedSong,
              let saved = SavedSong.find(song: song, in: modelContext)
        else { return }
        SavedSong.markPracticed(saved, in: modelContext)
    }

    /// Deliberately not called from `playbackRate`'s `didSet`: speeds persist
    /// only on an explicit save, so the list stays curated.
    @discardableResult
    func saveCurrentSong() -> SavedSong? {
        guard let modelContext, let song = selectedSong else { return nil }
        return SavedSong.save(song: song, speed: playbackRate, in: modelContext)
    }
}
