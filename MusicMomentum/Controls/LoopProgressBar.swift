//
//  LoopProgressBar.swift
//  MusicMomentum
//

import SwiftUI

/// A thin played bar, with the loop's clips as a lighter band under the
/// played fill.
struct LoopProgressBar: View {
    let time: TimeInterval
    let duration: TimeInterval?
    let loops: [Range<TimeInterval>]

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let length = max(duration ?? 0, 0.001)
            let played = duration == nil ? 0 : width * min(max(time / length, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.16))
                ForEach(Array(loops.enumerated()), id: \.offset) { _, range in
                    Rectangle()
                        .fill(.primary.opacity(0.28))
                        .frame(width: max(2, width * (range.upperBound - range.lowerBound) / length))
                        .offset(x: width * range.lowerBound / length)
                }
                Capsule().fill(.primary).frame(width: played)
            }
            .clipShape(.capsule)
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue(PlaybackScrubber.timeLabel(time))
    }
}

#Preview("Looping a chain", traits: .fixedLayout(width: 320, height: 40)) {
    LoopProgressBar(time: 80, duration: 260, loops: [62..<96, 142..<170])
        .padding()
}

#Preview("Loop off", traits: .fixedLayout(width: 320, height: 40)) {
    LoopProgressBar(time: 80, duration: 260, loops: [])
        .padding()
}

#Preview("No duration", traits: .fixedLayout(width: 320, height: 40)) {
    LoopProgressBar(time: 0, duration: nil, loops: [])
        .padding()
}
