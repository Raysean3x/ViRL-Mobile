import AVFoundation

let evenVoice = EvenVoice()

final class EvenVoice: @unchecked Sendable {
    private let lock = NSLock()
    private var isEnabled = false
    private var leveler: VoiceLeveler?

    func setEnabled(on: Bool) {
        lock.withLock {
            isEnabled = on
        }
    }

    func process(sampleBuffer: CMSampleBuffer) {
        guard lock.withLock({ isEnabled }) else {
            leveler = nil
            return
        }
        guard let layout = AudioSamplesLayout(sampleBuffer: sampleBuffer) else {
            return
        }
        if leveler?.sampleRate != layout.sampleRate || leveler?.channelCount != layout.channelCount {
            leveler = VoiceLeveler(sampleRate: layout.sampleRate, channelCount: layout.channelCount)
        }
        layout.change(sampleBuffer: sampleBuffer) { samples in
            leveler?.process(samples: &samples)
        }
    }
}
