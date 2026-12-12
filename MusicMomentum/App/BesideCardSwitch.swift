//
//  BesideCardSwitch.swift
//  MusicMomentum
//

#if os(iOS)
import SwiftUI

/// Which page runs beside the floating card. Saved's and Search's toolbars
/// each lead with the switch, so it stays put while the page under it
/// changes; a tab bar there was the phone's, a row taller and over the glow.
enum BesideCardSide: Hashable {
    case saved, search
}

extension EnvironmentValues {
    /// Set only beside the floating card.
    @Entry var besideCardSide: Binding<BesideCardSide>?
}

struct BesideCardSwitch: View {
    @Binding var side: BesideCardSide

    var body: some View {
        Picker("Show", selection: $side) {
            Text("Saved").tag(BesideCardSide.saved)
            Text("Search").tag(BesideCardSide.search)
        }
        .pickerStyle(.segmented)
        .fixedSize()
    }
}

#Preview {
    @Previewable @State var side = BesideCardSide.saved
    BesideCardSwitch(side: $side)
        .padding()
}
#endif
