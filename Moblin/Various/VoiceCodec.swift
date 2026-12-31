import Foundation

let voiceSampleRate = 16000.0
private let samplesPerPiece = 640
private let quietLevel: Int16 = 250
private let quietPieces = 12
private let startSamples = 1600
private let mostSamples = 6400

private let stepSizes: [Int] = [
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88,
    97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658,
    724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660,
    4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818,
    18500, 20350, 22385, 24623, 27086, 29794, 32767,
]
private let indexSteps = [-1, -1, -1, -1, 2, 4, 6, 8]

private struct VoiceCode {
    var value = 0
    var index = 0

    mutating func decode(_ nibble: Int) -> Int16 {
        let size = stepSizes[index]
        var difference = size >> 3
        if nibble & 4 != 0 {
            difference += size
        }
        if nibble & 2 != 0 {
            difference += size >> 1
        }
        if nibble & 1 != 0 {
            difference += size >> 2
        }
        value = min(max(nibble & 8 != 0 ? value - difference : value + difference, -32768), 32767)
        index = min(max(index + indexSteps[nibble & 7], 0), 88)
        return Int16(value)
    }

    mutating func encode(_ sample: Int16) -> Int {
        var difference = Int(sample) - value
        var nibble = 0
        if difference < 0 {
            nibble = 8
            difference = -difference
        }
        var size = stepSizes[index]
        for bit in [4, 2, 1] {
            if difference >= size {
                nibble |= bit
                difference -= size
            }
            size >>= 1
        }
        _ = decode(nibble)
        return nibble
    }
}

struct VoicePacker {
    private var code = VoiceCode()
    private var waiting: [Int16] = []
    private var number = 0
    private var quiet = quietPieces

    mutating func reset() {
        waiting = []
        quiet = quietPieces
    }

    mutating func append(samples: [Int16]) -> [Data] {
        waiting += samples
        var pieces: [Data] = []
        while waiting.count >= samplesPerPiece {
            let piece = Array(waiting[0 ..< samplesPerPiece])
            waiting.removeFirst(samplesPerPiece)
            let isLoud = piece.contains { $0 > quietLevel || $0 < -quietLevel }
            quiet = isLoud ? 0 : quiet + 1
            if quiet < quietPieces {
                pieces.append(pack(samples: piece))
            }
        }
        return pieces
    }

    private mutating func pack(samples: [Int16]) -> Data {
        let start = UInt16(bitPattern: Int16(code.value))
        var data = Data([1,
                         UInt8(number >> 8 & 255), UInt8(number & 255),
                         UInt8(start >> 8), UInt8(start & 255),
                         UInt8(code.index), 0])
        number += 1
        for index in stride(from: 0, to: samples.count - 1, by: 2) {
            let first = code.encode(samples[index])
            let second = code.encode(samples[index + 1])
            data.append(UInt8(first | second << 4))
        }
        return data
    }
}

func unpackVoice(data: Data) -> (speaker: Int, samples: [Float])? {
    let bytes = [UInt8](data)
    guard bytes.count > 8, bytes[0] == 1 else {
        return nil
    }
    let start = Int16(bitPattern: UInt16(bytes[4]) << 8 | UInt16(bytes[5]))
    var code = VoiceCode(value: Int(start), index: min(Int(bytes[6]), 88))
    var samples: [Float] = []
    samples.reserveCapacity((bytes.count - 8) * 2)
    for byte in bytes[8...] {
        samples.append(Float(code.decode(Int(byte & 15))) / 32768)
        samples.append(Float(code.decode(Int(byte >> 4))) / 32768)
    }
    return (Int(bytes[1]), samples)
}

private struct VoiceQueue {
    var samples: [Float] = []
    var position = 0
    var playing = false

    var count: Int {
        samples.count - position
    }

    mutating func append(_ new: [Float], scale: Int) {
        if position > 0 {
            samples.removeFirst(position)
            position = 0
        }
        samples += new
        if samples.count > mostSamples * scale {
            samples.removeFirst(samples.count - startSamples * scale)
        }
    }
}

struct VoiceMixer {
    private var queues: [Int: VoiceQueue] = [:]
    private let scale: Int

    init(sampleRate: Double = voiceSampleRate) {
        scale = Int(sampleRate / voiceSampleRate)
    }

    mutating func append(speaker: Int, samples: [Float]) {
        queues[speaker, default: VoiceQueue()].append(samples, scale: scale)
    }

    mutating func keep(speakers: Set<Int>) {
        queues = queues.filter { speakers.contains($0.key) }
    }

    mutating func render(into output: UnsafeMutableBufferPointer<Float>) {
        output.update(repeating: 0)
        for speaker in queues.keys {
            guard var queue = queues[speaker] else {
                continue
            }
            queues[speaker] = nil
            if !queue.playing, queue.count >= startSamples * scale {
                queue.playing = true
            }
            if queue.playing {
                let count = min(queue.count, output.count)
                for index in 0 ..< count {
                    output[index] += queue.samples[queue.position + index]
                }
                queue.position += count
                if queue.count == 0 {
                    queue.playing = false
                }
            }
            queues[speaker] = queue
        }
        for index in 0 ..< output.count {
            output[index] = min(max(output[index], -1), 1)
        }
    }
}

func makeVoiceTone(up: Bool) -> [Float] {
    let count = Int(voiceSampleRate * 0.16)
    return (0 ..< count + startSamples).map { index in
        guard index < count else {
            return 0
        }
        let time = Double(index) / voiceSampleRate
        let second = index > count / 2
        let frequency = second == up ? 880.0 : 587.0
        let fade = min(Double(index), Double(count - index), 160) / 160
        return Float(sin(2 * .pi * frequency * time) * fade * 0.18)
    }
}
