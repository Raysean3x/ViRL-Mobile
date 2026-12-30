import Foundation

private let size = 1024
private let hop = 512
private let bins = size / 2 + 1
private let quietestGain: Float = 0.2
private let quietestRumbleGain: Float = 0.1
private let rumbleFrequency = 110.0
private let minimumWindows = 12
private let framesPerWindow = 19
private let minimumBias: Float = 2.0
private let quietPlaceLevel: Float = -54
private let loudPlaceLevel: Float = -42
private let amountStep: Float = 0.004

private func makeBuffer(_ values: [Float]) -> UnsafeMutableBufferPointer<Float> {
    let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: values.count)
    _ = buffer.initialize(from: values)
    return buffer
}

private final class FourierTransform {
    private let cosines: UnsafeMutableBufferPointer<Float>
    private let sines: UnsafeMutableBufferPointer<Float>
    private let swaps: [(Int, Int)]

    init() {
        cosines = makeBuffer((0 ..< size / 2).map { Float(cos(2 * Double.pi * Double($0) / Double(size))) })
        sines = makeBuffer((0 ..< size / 2).map { Float(sin(2 * Double.pi * Double($0) / Double(size))) })
        let bits = size.trailingZeroBitCount
        swaps = (0 ..< size).compactMap { index in
            let other = (0 ..< bits).reduce(0) { $0 | (index >> $1 & 1) << (bits - 1 - $1) }
            return other > index ? (index, other) : nil
        }
    }

    deinit {
        cosines.deallocate()
        sines.deallocate()
    }

    func transform(real: UnsafeMutableBufferPointer<Float>,
                   imaginary: UnsafeMutableBufferPointer<Float>,
                   inverse: Bool)
    {
        for (first, second) in swaps {
            real.swapAt(first, second)
            imaginary.swapAt(first, second)
        }
        let direction: Float = inverse ? 1 : -1
        var half = 1
        while half < size {
            let step = size / (2 * half)
            for start in stride(from: 0, to: size, by: 2 * half) {
                for offset in 0 ..< half {
                    let cosine = cosines[offset * step]
                    let sine = direction * sines[offset * step]
                    let low = start + offset
                    let high = low + half
                    let x = real[high] * cosine - imaginary[high] * sine
                    let y = real[high] * sine + imaginary[high] * cosine
                    real[high] = real[low] - x
                    imaginary[high] = imaginary[low] - y
                    real[low] += x
                    imaginary[low] += y
                }
            }
            half *= 2
        }
    }
}

private final class LoudPlaceChannel {
    let input = makeBuffer(Array(repeating: 0, count: size))
    let output = makeBuffer(Array(repeating: 0, count: size))
    let real = makeBuffer(Array(repeating: 0, count: size))
    let imaginary = makeBuffer(Array(repeating: 0, count: size))

    deinit {
        for buffer in [input, output, real, imaginary] {
            buffer.deallocate()
        }
    }

    func analyze(fourier: FourierTransform, window: UnsafeMutableBufferPointer<Float>) {
        for index in 0 ..< size {
            real[index] = input[index] * window[index]
            imaginary[index] = 0
        }
        fourier.transform(real: real, imaginary: imaginary, inverse: false)
    }

    func addPower(to power: UnsafeMutableBufferPointer<Float>, scale: Float) {
        for bin in 0 ..< bins {
            power[bin] += (real[bin] * real[bin] + imaginary[bin] * imaginary[bin]) * scale
        }
    }

    func synthesize(fourier: FourierTransform,
                    window: UnsafeMutableBufferPointer<Float>,
                    gains: UnsafeMutableBufferPointer<Float>)
    {
        for index in 0 ..< size {
            let gain = gains[index < bins ? index : size - index]
            real[index] *= gain
            imaginary[index] *= gain
        }
        fourier.transform(real: real, imaginary: imaginary, inverse: true)
        for index in 0 ..< hop {
            output[index] = output[index + hop]
            output[index + hop] = 0
            input[index] = input[index + hop]
        }
        for index in 0 ..< size {
            output[index] += real[index] * window[index] / Float(size)
        }
    }
}

final class LoudPlaceFilter {
    let sampleRate: Double
    private(set) var amount: Float = 0
    private let fourier = FourierTransform()
    private let window = makeBuffer((0 ..< size).map {
        Float(sin(Double.pi * (Double($0) + 0.5) / Double(size)))
    })
    private let rumbleBins: Int
    private let heard: Range<Int>
    private let channels: [LoudPlaceChannel]
    private var position = 0
    private let power = makeBuffer(Array(repeating: 0, count: bins))
    private let smooth = makeBuffer(Array(repeating: 0, count: bins))
    private let minimums = makeBuffer(Array(repeating: .infinity, count: bins * minimumWindows))
    private let currentMinimum = makeBuffer(Array(repeating: .infinity, count: bins))
    private let noise = makeBuffer(Array(repeating: 0, count: bins))
    private let gains = makeBuffer(Array(repeating: 1, count: bins))
    private let cleaned = makeBuffer(Array(repeating: 0, count: bins))
    private var framesInWindow = 0
    private var windowCount = 0

    init(sampleRate: Double, channelCount: Int) {
        self.sampleRate = sampleRate
        let perBin = sampleRate / Double(size)
        rumbleBins = Int((rumbleFrequency / perBin).rounded(.up))
        heard = Int(200 / perBin) ..< min(Int(7000 / perBin), bins)
        channels = (0 ..< channelCount).map { _ in LoudPlaceChannel() }
    }

    deinit {
        for buffer in [window, power, smooth, minimums, currentMinimum, noise, gains, cleaned] {
            buffer.deallocate()
        }
    }

    func channelCount() -> Int {
        channels.count
    }

    func process(samples: inout [[Float]]) {
        guard samples.count == channels.count, let count = samples.first?.count else {
            return
        }
        for index in 0 ..< count {
            for (number, channel) in channels.enumerated() {
                let sample = samples[number][index]
                samples[number][index] = channel.output[position]
                channel.input[hop + position] = sample
            }
            position += 1
            if position == hop {
                position = 0
                processFrame()
            }
        }
    }

    private func processFrame() {
        power.update(repeating: 0)
        for channel in channels {
            channel.analyze(fourier: fourier, window: window)
            channel.addPower(to: power, scale: 1 / Float(channels.count))
        }
        updateNoise()
        updateAmount()
        updateGains()
        for channel in channels {
            channel.synthesize(fourier: fourier, window: window, gains: gains)
        }
    }

    private func updateNoise() {
        for bin in 0 ..< bins {
            smooth[bin] = 0.8 * smooth[bin] + 0.2 * power[bin]
            currentMinimum[bin] = min(currentMinimum[bin], smooth[bin])
        }
        framesInWindow += 1
        guard framesInWindow == framesPerWindow else {
            return
        }
        framesInWindow = 0
        let start = windowCount % minimumWindows * bins
        windowCount += 1
        for bin in 0 ..< bins {
            minimums[start + bin] = currentMinimum[bin]
            currentMinimum[bin] = smooth[bin]
            var minimum = Float.infinity
            for window in 0 ..< minimumWindows {
                minimum = min(minimum, minimums[window * bins + bin])
            }
            noise[bin] = minimumBias * minimum
        }
    }

    private func updateAmount() {
        guard windowCount > 1 else {
            return
        }
        var total: Float = 0
        for bin in heard {
            total += noise[bin]
        }
        let level = 10 * log10(max(2 * total / Float(size * size / 2), 1e-12))
        let wanted = min(max((level - quietPlaceLevel) / (loudPlaceLevel - quietPlaceLevel), 0), 1)
        amount += min(max(wanted - amount, -amountStep), amountStep)
    }

    private func updateGains() {
        guard amount > 0 else {
            gains.update(repeating: 1)
            return
        }
        for bin in 0 ..< bins {
            let level = power[bin]
            let noise = max(noise[bin], 1e-9)
            let ratio = 0.94 * cleaned[bin] / noise + 0.06 * max(level / noise - 1, 0)
            let gain = max(ratio / (1 + ratio), quietestGain)
            cleaned[bin] = gain * gain * level
            gains[bin] = 1 - amount * (1 - (bin < rumbleBins ? quietestRumbleGain : gain))
        }
    }
}
