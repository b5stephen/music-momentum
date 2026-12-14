//
//  SongPick.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// How a pick reaches Practice where a tap practises (the Search tab, Saved's
/// search beside the floating card, and the Mac's search): the tap is
/// `practise`, and a row's menu adds Save & Practise and Add to List.
struct SongPick {
    var practise: @MainActor (Song) -> Void
    var saveAndPractise: @MainActor (Song) -> Void
    var lists: [PracticeList] = []
    /// Asks for the new list's name; `save` runs only if one is created.
    var newList: @MainActor (_ save: @escaping @MainActor () -> SavedSong) -> Void = { _ in }
    /// What `practise` is called. The Mac's Lists loads a song where it is.
    var verb = "Practise"
    /// The Mac's Save, which files a song without loading it.
    var save: @MainActor (Song) -> Void = { _ in }
    /// The list the Mac's Lists is showing, which a row offers to add to.
    var listTarget: PracticeList?
}

extension EnvironmentValues {
    /// `nil` in the add-to sheets, which pick to add rather than to practise.
    @Entry var songPick: SongPick?
}
