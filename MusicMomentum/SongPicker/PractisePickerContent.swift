//
//  PractisePickerContent.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// `SongPickerContent` where a tap goes to Practice. It sits inside the
/// stack, so it reads the pick that `practisePicking` hands down from outside
/// it, where pushed pages get it too.
struct PractisePickerContent: View {
    let navigator: PickerNavigator

    @Environment(\.songPick) private var pick

    var body: some View {
        SongPickerContent(navigator: navigator) { pick?.practise($0) }
    }
}
