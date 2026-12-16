//
//  SavedSpeed.swift
//  MusicMomentum
//

import MusicKit
import SwiftData
import SwiftUI

/// A saved song's speed at the end of a picker row, as Saved's own rows show
/// it, so a song already being practised stands out wherever it's found: in
/// coral, or a cover's text colour over its ground. Nothing for an unsaved
/// song.
struct SavedSpeed: View {
    private let song: Song
    @Query private var matches: [SavedSong]
    @Environment(\.groundForeground) private var groundForeground

    init(song: Song) {
        self.song = song
        let songID = song.id.rawValue
        // `SavedSong.find`'s rule: a library ID saved on another device only
        // matches through the catalog ID.
        if let catalogID = song.catalogID {
            let wanted: String? = catalogID
            _matches = Query(filter: #Predicate<SavedSong> {
                $0.songID == songID || $0.songID == catalogID || $0.catalogID == wanted || $0.releaseID == wanted
            })
        } else {
            _matches = Query(filter: #Predicate<SavedSong> { $0.songID == songID })
        }
    }

    var body: some View {
        if let saved = matches.best(for: song) {
            Text("\(saved.percent)%")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(groundForeground ?? .accentText)
                .accessibilityLabel("Saved at \(saved.percent)%")
        }
    }
}
