import AVFoundation

struct AudioSamplesLayout {
    let sampleRate: Double
    let channelCount: Int
    let isPlanar: Bool

    init?(sampleBuffer: CMSampleBuffer) {
        guard let description = sampleBuffer.formatDescription?.audioStreamBasicDescription else {
            return nil
        }
        sampleRate = description.mSampleRate
        channelCount = Int(description.mChannelsPerFrame)
        isPlanar = description.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        guard (1 ... 2).contains(channelCount), sampleRate >= 16000 else {
            return nil
        }
    }

    private func change(count: Int,
                        read: (Int) -> Float,
                        write: (Int, Float) -> Void,
                        using process: (inout [[Float]]) -> Void)
    {
        let frameCount = count / channelCount
        func position(_ channel: Int, _ frame: Int) -> Int {
            isPlanar ? channel * frameCount + frame : frame * channelCount + channel
        }
        var samples = (0 ..< channelCount).map { channel in
            (0 ..< frameCount).map { read(position(channel, $0)) }
        }
        process(&samples)
        for channel in 0 ..< channelCount {
            for frame in 0 ..< frameCount {
                write(position(channel, frame), samples[channel][frame])
            }
        }
    }

    func change(sampleBuffer: CMSampleBuffer, using process: (inout [[Float]]) -> Void) {
        _ = sampleBuffer.foreachAudioSample(float32: { samples, count in
            change(count: count, read: { samples[$0] }, write: { samples[$0] = $1 }, using: process)
        }, int16: { samples, count in
            change(count: count, read: { Float(samples[$0]) / 32768 }, write: {
                samples[$0] = Int16(min(max($1 * 32768, -32768), 32767))
            }, using: process)
        })
    }
}
