import AVFoundation

let loudPlaceHelper = LoudPlaceHelper()

final class LoudPlaceHelper: @unchecked Sendable {
    private let lock = NSLock()
    private var isEnabled = false
    private var latestAmount: Float = 0
    private var filter: LoudPlaceFilter?

    func setEnabled(on: Bool) {
        lock.withLock {
            isEnabled = on
            latestAmount = 0
        }
    }

    func amount() -> Float {
        lock.withLock {
            latestAmount
        }
    }

    func process(sampleBuffer: CMSampleBuffer) {
        guard lock.withLock({ isEnabled }) else {
            filter = nil
            return
        }
        guard let layout = AudioSamplesLayout(sampleBuffer: sampleBuffer) else {
            return
        }
        if filter?.sampleRate != layout.sampleRate || filter?.channelCount() != layout.channelCount {
            filter = LoudPlaceFilter(sampleRate: layout.sampleRate, channelCount: layout.channelCount)
        }
        layout.change(sampleBuffer: sampleBuffer) { samples in
            filter?.process(samples: &samples)
        }
        lock.withLock {
            latestAmount = filter?.amount ?? 0
        }
    }
}
