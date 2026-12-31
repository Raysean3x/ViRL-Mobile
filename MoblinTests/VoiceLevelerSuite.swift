import Foundation
@testable import Moblin
import Testing

private func level(afterTalkingAt amplitude: Float) -> Float {
    let leveler = VoiceLeveler(sampleRate: 48000, channelCount: 1)
    var peak: Float = 0
    for second in 0 ..< 8 {
        var samples = [(0 ..< 48000).map { index -> Float in
            let isTalking = index % 24000 < 16000
            return isTalking ? amplitude * sin(Float(index) * 2 * .pi * 300 / 48000) : 0
        }]
        leveler.process(samples: &samples)
        if second == 7 {
            peak = samples[0].map { abs($0) }.max() ?? 0
        }
    }
    return peak
}

struct VoiceLevelerSuite {
    @Test
    func quietVoiceGetsLouder() {
        #expect(level(afterTalkingAt: 0.03) > 0.06)
    }

    @Test
    func loudVoiceStaysUnderTheLimit() {
        #expect(level(afterTalkingAt: 1) <= 0.85)
    }
}
