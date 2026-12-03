//
//  SongPick.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// How a pick reaches Practice where a tap practises (the Search tab, and
/// Saved's search beside the floating card): `choose` is the tap, which
/// follows the person's `TapChoice`, and a row's context menu offers the two
/// actions outright, and Add to List.
struct SongPick {
    var choose: @MainActor (Song) -> Void
    var practise: @MainActor (Song) -> Void
    var saveAndPractise: @MainActor (Song) -> Void
    var lists: [PracticeList] = []
    /// Asks for the new list's name; `save` runs only if one is created.
    var newList: @MainActor (_ save: @escaping @MainActor () -> SavedSong) -> Void = { _ in }
}

extension EnvironmentValues {
    /// `nil` in the add-to sheets, which pick to add rather than to practise.
    @Entry var songPick: SongPick?
}
