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

/// Drawn as the list chips beside the card are, inside the toolbar's own
/// glass: the chosen side a solid fill of the text colour. The system's
/// segmented control was the one grey, solid shape in a bar of glass.
struct BesideCardSwitch: View {
    @Binding var side: BesideCardSide
    /// The side already showing was tapped, as a tab is reselected: Search
    /// goes back to its first page from however deep it is.
    var onReselect: () -> Void = {}

    var body: some View {
        HStack(spacing: 2) {
            segment("Saved", .saved)
            segment("Search", .search)
        }
        .fixedSize()
        .animation(.snappy(duration: 0.2), value: side)
    }

    private func segment(_ title: String, _ value: BesideCardSide) -> some View {
        let isSelected = side == value
        return Button {
            if side == value { onReselect() } else { side = value }
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isSelected ? Color.systemBackground : Color.label)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color.label : Color.clear, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    @Previewable @State var side = BesideCardSide.saved
    BesideCardSwitch(side: $side)
        .padding(6)
        .glassEffect(in: .capsule)
        .padding()
}
#endif
