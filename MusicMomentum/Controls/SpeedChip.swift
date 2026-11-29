//
//  SpeedChip.swift
//  MusicMomentum
//

#if os(macOS)
import SwiftUI

/// The speed as a small glass chip: drag or scroll it to change speed, click
/// it for Practice's knob, right-click for the presets.
struct SpeedChip: View {
    @Bindable var controller: PlaybackController
    let savedSpeed: Double?
    /// Paints the knob's popover, as the card around the chip is painted.
    let palette: ArtworkPalette?
    /// Bumped by the menus' Set Speed…, to open the knob ready to type.
    var editRequest = 0

    @State private var showsWheel = false
    /// The knob's popover was opened by Set Speed…, so it opens typing.
    @State private var wheelOpensTyping = false
    @State private var wheelEditRequest = 0

    private var speedPercent: Int { controller.speedPercent }
    private var savedPercent: Int? { savedSpeed.map { Int(($0 * 100).rounded()) } }

    var body: some View {
        // Held at the widest speed's width, so the chip and the knob's
        // popover don't shift between 99 and 100; the reading is centred in
        // it, since trailing left two-digit speeds sitting off to one side.
        ZStack {
            percentLabel(100).hidden()
            percentLabel(speedPercent)
        }
        .monospacedDigit()
        .padding(.horizontal, 9)
        .frame(height: 24)
        .modifier(ButtonGlass())
        .contentShape(.capsule)
        .speedDragInput(speed: $controller.playbackRate, range: PlaybackController.speedRange)
        .onTapGesture { showsWheel.toggle() }
        .popover(isPresented: $showsWheel, arrowEdge: .bottom) { speedWheel }
        .onChange(of: showsWheel) { _, shows in if !shows { wheelOpensTyping = false } }
        .onChange(of: editRequest) { editSpeed() }
        .contextMenu {
            Button("Type Speed\u{2026}") { editSpeed() }
            Divider()
            SpeedPresetItems(percent: speedPercent, savedPercent: savedPercent) { controller.setSpeed(percent: $0) }
        }
        .help("Click for the speed knob; drag, scroll or \u{2191} \u{2193} to change speed, \u{21E7} for 5% steps")
        .accessibilityElement()
        .accessibilityLabel("Speed")
        .accessibilityValue("\(speedPercent)%")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { showsWheel = true }
        .accessibilityAdjustableAction { direction in
            controller.stepSpeed(up: direction == .increment)
        }
    }

    private func percentLabel(_ percent: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text("\(percent)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
            Text("%")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .opacity(0.6)
        }
    }

    private var speedWheel: some View {
        SpeedWheelPicker(
            speed: $controller.playbackRate, savedSpeed: savedSpeed, diameter: 200,
            startsEditing: wheelOpensTyping, editRequest: wheelEditRequest
        )
            .padding(18)
            .modifier(ArtworkGround(palette: palette, isPlaying: controller.isPlaying))
    }

    /// Opens the knob with its readout ready to type into, or, if it's
    /// already open, starts typing there.
    private func editSpeed() {
        if showsWheel {
            wheelEditRequest += 1
        } else {
            wheelOpensTyping = true
            showsWheel = true
        }
    }
}

@MainActor
private func chipPreview(rate: Double, saved: Double?) -> some View {
    let controller = PlaybackController()
    controller.playbackRate = rate
    return SpeedChip(controller: controller, savedSpeed: saved, palette: nil)
        .padding(24)
}

#Preview("Saved speed", traits: .fixedLayout(width: 160, height: 80)) {
    chipPreview(rate: 0.75, saved: 0.75)
}

#Preview("Unsaved change", traits: .fixedLayout(width: 160, height: 80)) {
    chipPreview(rate: 1.0, saved: 0.8)
}
#endif
