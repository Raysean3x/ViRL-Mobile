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
        guard let description = sampleBuffer.formatDescription?.audioStreamBasicDescription else {
            return
        }
        let channelCount = Int(description.mChannelsPerFrame)
        guard (1 ... 2).contains(channelCount), description.mSampleRate >= 16000 else {
            return
        }
        if filter?.sampleRate != description.mSampleRate || filter?.channelCount() != channelCount {
            filter = LoudPlaceFilter(sampleRate: description.mSampleRate, channelCount: channelCount)
        }
        let isPlanar = description.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        _ = sampleBuffer.foreachAudioSample(float32: { samples, count in
            process(count: count, channelCount: channelCount, isPlanar: isPlanar) {
                samples[$0]
            } write: {
                samples[$0] = $1
            }
        }, int16: { samples, count in
            process(count: count, channelCount: channelCount, isPlanar: isPlanar) {
                Float(samples[$0]) / 32768
            } write: {
                samples[$0] = Int16(min(max($1 * 32768, -32768), 32767))
            }
        })
        lock.withLock {
            latestAmount = filter?.amount ?? 0
        }
    }

    private func process(count: Int,
                         channelCount: Int,
                         isPlanar: Bool,
                         read: (Int) -> Float,
                         write: (Int, Float) -> Void)
    {
        let frameCount = count / channelCount
        func position(_ channel: Int, _ frame: Int) -> Int {
            isPlanar ? channel * frameCount + frame : frame * channelCount + channel
        }
        var samples = (0 ..< channelCount).map { channel in
            (0 ..< frameCount).map { read(position(channel, $0)) }
        }
        filter?.process(samples: &samples)
        for channel in 0 ..< channelCount {
            for frame in 0 ..< frameCount {
                write(position(channel, frame), samples[channel][frame])
            }
        }
    }
}
