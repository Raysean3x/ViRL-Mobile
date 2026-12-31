import AVFoundation

let discordSampleRate = 48000.0
let discordFrameSamples = 960

private func makeOpusFormat(channels: UInt32, frames: UInt32) -> AVAudioFormat? {
    var description = AudioStreamBasicDescription(
        mSampleRate: discordSampleRate,
        mFormatID: kAudioFormatOpus,
        mFormatFlags: 0,
        mBytesPerPacket: 0,
        mFramesPerPacket: frames,
        mBytesPerFrame: 0,
        mChannelsPerFrame: channels,
        mBitsPerChannel: 0,
        mReserved: 0
    )
    return AVAudioFormat(streamDescription: &description)
}

func opusPacketSamples(packet: Data) -> Int? {
    guard let first = packet.first else {
        return nil
    }
    let config = Int(first >> 3)
    let frameSamples = if config < 12 {
        [480, 960, 1920, 2880][config & 3]
    } else if config < 16 {
        [480, 960][config & 1]
    } else {
        [120, 240, 480, 960][config & 3]
    }
    let frames: Int
    switch first & 3 {
    case 0:
        frames = 1
    case 1, 2:
        frames = 2
    default:
        guard packet.count > 1 else {
            return nil
        }
        frames = Int(packet[packet.startIndex + 1] & 0x3F)
    }
    let samples = frames * frameSamples
    return samples > 0 && samples <= 5760 ? samples : nil
}

final class DiscordOpusDecoder {
    private var samples = 0
    private var converter: AVAudioConverter?
    private var output: AVAudioPCMBuffer?
    private var input: AVAudioCompressedBuffer?

    func decode(packet: Data) -> [Float]? {
        guard let samples = opusPacketSamples(packet: packet) else {
            return nil
        }
        if samples != self.samples {
            setup(samples: samples)
        }
        guard let converter, let output, let input, packet.count <= input.maximumPacketSize else {
            return nil
        }
        packet.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else {
                return
            }
            input.data.copyMemory(from: base, byteCount: bytes.count)
        }
        input.byteLength = UInt32(packet.count)
        input.packetCount = 1
        input.packetDescriptions?.pointee = AudioStreamPacketDescription(
            mStartOffset: 0,
            mVariableFramesInPacket: 0,
            mDataByteSize: UInt32(packet.count)
        )
        nonisolated(unsafe) var isTaken = false
        nonisolated(unsafe) let source = input
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            guard !isTaken else {
                status.pointee = .noDataNow
                return nil
            }
            isTaken = true
            status.pointee = .haveData
            return source
        }
        guard error == nil, output.frameLength > 0, let channels = output.floatChannelData else {
            return nil
        }
        return (0 ..< Int(output.frameLength)).map { (channels[0][$0] + channels[1][$0]) / 2 }
    }

    private func setup(samples: Int) {
        self.samples = samples
        converter = nil
        guard let from = makeOpusFormat(channels: 2, frames: UInt32(samples)),
              let to = AVAudioFormat(standardFormatWithSampleRate: discordSampleRate, channels: 2)
        else {
            return
        }
        converter = AVAudioConverter(from: from, to: to)
        output = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: AVAudioFrameCount(samples))
        input = AVAudioCompressedBuffer(format: from, packetCapacity: 1, maximumPacketSize: 4000)
        if converter == nil {
            logger.info("discord: Failed to create decoder for \(samples) samples")
        }
    }
}

final class DiscordOpusEncoder {
    private let converter: AVAudioConverter
    private let input: AVAudioPCMBuffer
    private let output: AVAudioCompressedBuffer

    init?() {
        guard let from = AVAudioFormat(standardFormatWithSampleRate: discordSampleRate, channels: 1),
              let to = makeOpusFormat(channels: 1, frames: UInt32(discordFrameSamples)),
              let converter = AVAudioConverter(from: from, to: to),
              let input = AVAudioPCMBuffer(pcmFormat: from,
                                           frameCapacity: AVAudioFrameCount(discordFrameSamples))
        else {
            return nil
        }
        converter.bitRate = 64000
        self.converter = converter
        self.input = input
        output = AVAudioCompressedBuffer(format: to, packetCapacity: 1, maximumPacketSize: 1500)
    }

    func encode(samples: ArraySlice<Float>) -> Data? {
        guard samples.count == discordFrameSamples, let channel = input.floatChannelData?[0] else {
            return nil
        }
        for (index, sample) in samples.enumerated() {
            channel[index] = sample
        }
        input.frameLength = AVAudioFrameCount(discordFrameSamples)
        nonisolated(unsafe) var isTaken = false
        nonisolated(unsafe) let source = input
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            guard !isTaken else {
                status.pointee = .noDataNow
                return nil
            }
            isTaken = true
            status.pointee = .haveData
            return source
        }
        guard error == nil, output.byteLength > 0 else {
            return nil
        }
        return Data(bytes: output.data, count: Int(output.byteLength))
    }
}
