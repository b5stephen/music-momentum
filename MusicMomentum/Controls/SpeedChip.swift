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
        SpeedChipPanel(
            speed: $controller.playbackRate,
            savedSpeed: savedSpeed,
            canSave: controller.selectedSong != nil,
            opensTyping: wheelOpensTyping,
            editRequest: wheelEditRequest,
            save: { _ = controller.saveCurrentSong() }
        )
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

/// The chip's popover: Practice's knob, which changes the speed as it turns,
/// over Save Speed and Done. Done, the default, says outright that closing
/// keeps the speed unsaved; a lone save button, however worded, read as
/// needed for the turn to count. Both always there, so the popover never
/// changes size.
private struct SpeedChipPanel: View {
    @Binding var speed: Double
    let savedSpeed: Double?
    let canSave: Bool
    var opensTyping = false
    var editRequest = 0
    let save: () -> Void

    @Environment(\.dismiss) private var dismiss
    /// While the readout takes typing, Return and Escape are the field's.
    @State private var isTyping = false

    private var percent: Int { Int((speed * 100).rounded()) }
    private var isSaved: Bool {
        savedSpeed.map { Int(($0 * 100).rounded()) } == percent
    }

    var body: some View {
        VStack(spacing: 16) {
            SpeedWheelPicker(
                speed: $speed, savedSpeed: savedSpeed, diameter: 200,
                startsEditing: opensTyping, editRequest: editRequest,
                onTypingChanged: { isTyping = $0 }
            )
            HStack(spacing: 10) {
                Button("Save Speed") {
                    save()
                    dismiss()
                }
                .disabled(!canSave || isSaved)
                .help("Open this song at \(percent)% from now on (\u{2318}S)")
                .accessibilityLabel(savedSpeed != nil ? "Update saved speed to \(percent)%" : "Save at \(percent)%")
                Button("Done") { dismiss() }
                    .keyboardShortcut(isTyping ? nil : .defaultAction)
                    .help("Close, playing at \(percent)% without saving it")
            }
            .controlSize(.large)
        }
        .padding(18)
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

@MainActor
private func panelPreview(rate: Double, saved: Double?, palette: ArtworkPalette?) -> some View {
    SpeedChipPanel(speed: .constant(rate), savedSpeed: saved, canSave: true, save: {})
        .modifier(ArtworkGround(palette: palette, isPlaying: false))
}

#Preview("Popover, unsaved change") {
    HStack(alignment: .top, spacing: 24) {
        panelPreview(rate: 0.65, saved: 0.75, palette: nil)
        panelPreview(rate: 0.65, saved: 0.75, palette: ArtworkPalette(cover: OKLCH(red: 0.43, green: 0.16, blue: 0.37)))
        panelPreview(rate: 0.75, saved: 0.75, palette: ArtworkPalette(cover: OKLCH(red: 0.43, green: 0.16, blue: 0.37)))
    }
    .padding()
}
#endif
