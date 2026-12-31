import Foundation

private let hop = 128
private let ceiling: Float = 0.84
private let targetLevel: Float = -23
private let mostBoost: Float = 12
private let mostCut: Float = -8
private let quietestVoice: Float = -50
private let voiceOverNoise: Float = 9
private let loudestBoostedNoise: Float = -49
private let compressAbove: Float = -13
private let compressAmount: Float = 0.65
private let closeEnough: Float = 2
private let floorWindows = 12

private func decibels(_ power: Float) -> Float {
    10 * log10(max(power, 1e-10))
}

final class VoiceLeveler {
    let sampleRate: Double
    let channelCount: Int
    private(set) var gain: Float = 0
    private let hopSeconds: Float
    private let highPass: Float
    private var highPassInput: Float = 0
    private var highPassOutput: Float = 0
    private var delayed: [[Float]]
    private var current: [[Float]]
    private var output: [[Float]]
    private var position = 0
    private var power: Float = 0
    private var fastPower: Float = 0
    private var floorPower: Float = 0
    private var voiceLevel: Float = targetLevel
    private var quietSeconds: Float = 0
    private var floorWindow = 0
    private var hopsInWindow = 0
    private var windowMinimum: Float = .infinity
    private var minimums: [Float] = Array(repeating: .infinity, count: floorWindows)
    private var needed: Float = 1
    private var boundary: Float = 1

    init(sampleRate: Double, channelCount: Int) {
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        hopSeconds = Float(Double(hop) / sampleRate)
        highPass = Float(exp(-2 * Double.pi * 120 / sampleRate))
        let silence = Array(repeating: Array(repeating: Float(0), count: hop), count: channelCount)
        delayed = silence
        current = silence
        output = silence
    }

    func process(samples: inout [[Float]]) {
        guard samples.count == channelCount, let count = samples.first?.count else {
            return
        }
        for index in 0 ..< count {
            for channel in 0 ..< channelCount {
                let sample = samples[channel][index]
                samples[channel][index] = output[channel][position]
                current[channel][position] = sample
            }
            position += 1
            if position == hop {
                position = 0
                processHop()
            }
        }
    }

    private func smoothing(_ seconds: Float) -> Float {
        1 - exp(-hopSeconds / seconds)
    }

    private func processHop() {
        var peak: Float = 0
        var sum: Float = 0
        for index in 0 ..< hop {
            var mixed: Float = 0
            for channel in 0 ..< channelCount {
                let sample = current[channel][index]
                peak = max(peak, abs(sample))
                mixed += sample
            }
            mixed /= Float(channelCount)
            highPassOutput = highPass * (highPassOutput + mixed - highPassInput)
            highPassInput = mixed
            sum += highPassOutput * highPassOutput
        }
        let hopPower = sum / Float(hop)
        updateLevels(hopPower: hopPower)
        updateGain()
        let wanted = pow(10, (gain - compression()) / 20)
        let nextNeeded = peak * wanted > ceiling ? ceiling / peak : wanted
        writeOutput(end: min(needed, nextNeeded, boundary * pow(10, 100 * hopSeconds / 20)))
        needed = nextNeeded
        swap(&delayed, &current)
    }

    private func updateLevels(hopPower: Float) {
        power += (hopPower - power) * smoothing(0.1)
        fastPower += (hopPower - fastPower) * smoothing(hopPower > fastPower ? 0.008 : 0.15)
        floorPower += (hopPower - floorPower) * smoothing(0.04)
        if hopPower > 1e-9 {
            windowMinimum = min(windowMinimum, decibels(floorPower))
        }
        hopsInWindow += 1
        guard Float(hopsInWindow) * hopSeconds >= 1 else {
            return
        }
        minimums[floorWindow] = windowMinimum
        floorWindow = (floorWindow + 1) % floorWindows
        hopsInWindow = 0
        windowMinimum = .infinity
    }

    private func noiseLevel() -> Float {
        let minimum = min(minimums.min() ?? .infinity, windowMinimum)
        return minimum.isFinite ? minimum : -100
    }

    private func updateGain() {
        let level = decibels(power)
        let noise = noiseLevel()
        guard level > quietestVoice, level > noise + voiceOverNoise else {
            quietSeconds += hopSeconds
            if quietSeconds > 3 {
                moveGain(to: min(gain, 0), rise: 1, fall: 1)
            }
            return
        }
        quietSeconds = 0
        voiceLevel += (level - voiceLevel) * smoothing(level > voiceLevel ? 0.4 : 1.8)
        let boost = min(max(loudestBoostedNoise - noise, 0), mostBoost)
        let wanted = min(max(targetLevel - voiceLevel, mostCut), boost)
        if abs(wanted - gain) > closeEnough || gain > boost {
            moveGain(to: wanted, rise: 5, fall: 14)
        }
    }

    private func moveGain(to wanted: Float, rise: Float, fall: Float) {
        gain += min(max(wanted - gain, -fall * hopSeconds), rise * hopSeconds)
    }

    private func compression() -> Float {
        max(decibels(fastPower) + gain - compressAbove, 0) * compressAmount
    }

    private func writeOutput(end: Float) {
        let step = (end - boundary) / Float(hop)
        for channel in 0 ..< channelCount {
            for index in 0 ..< hop {
                output[channel][index] = delayed[channel][index] * (boundary + step * Float(index))
            }
        }
        boundary = end
    }
}
