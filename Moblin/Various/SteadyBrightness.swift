import Foundation

private let holdSeconds = 1.8
private let settleSeconds = 1.5
private let glideSpeed = 1.6
private let noticeable = 0.12
private let done = 0.03
private let bigChange = 1.7
private let mostBrighter = 0.9
private let mostDarker = -0.3

struct SteadyBrightness {
    private var level: Double?
    private var steady: Double?
    private var aperture = 0.0
    private var overexposure = 0.0
    private var isTooDark = false
    private var speed = 0.0
    private var latestTime: Double?
    private var startTime: Double?
    private var darkerSince: Double?
    private var isGliding = false
    private var isBigChange = false

    mutating func reset() {
        self = SteadyBrightness()
    }

    mutating func add(
        iso: Double,
        exposure: Double,
        aperture: Double,
        bias: Double,
        offset: Double,
        time: Double
    ) {
        guard iso > 0, exposure > 0, aperture > 0 else {
            return
        }
        let newLevel = log2(iso * exposure / (aperture * aperture)) - bias
        if let level, abs(aperture - self.aperture) > 0.05 {
            steady = steady.map { $0 + newLevel - level }
        }
        self.aperture = aperture
        overexposure = max(offset, 0)
        isTooDark = offset < -0.15
        step(level: newLevel, time: time)
        level = newLevel
    }

    func gain() -> Double? {
        guard let steady, let level else {
            return nil
        }
        let stops = min(max(steady - level, mostDarker), mostBrighter)
        return abs(stops) > 0.004 ? pow(2, stops) : nil
    }

    private mutating func step(level: Double, time: Double) {
        let elapsed = min(max(time - (latestTime ?? time), 0), 0.2)
        latestTime = time
        let startTime = startTime ?? time
        self.startTime = startTime
        guard let current = steady, time - startTime > settleSeconds else {
            steady = level
            return
        }
        let darker = current - level
        if darker + overexposure > bigChange {
            isBigChange = true
        } else if abs(darker) < 0.1, overexposure < 0.3 {
            isBigChange = false
        }
        if isBigChange {
            stopGliding()
            follow(current: current,
                   level: level,
                   seconds: overexposure > 0.2 ? 0 : 0.25,
                   elapsed: elapsed)
        } else if darker < 0 {
            stopGliding()
            follow(current: current, level: level, seconds: isTooDark ? 0 : 0.15, elapsed: elapsed)
        } else if isGliding {
            glide(current: current, level: level, elapsed: elapsed)
        } else if darker < noticeable {
            darkerSince = nil
            follow(current: current, level: level, seconds: 2, elapsed: elapsed)
        } else {
            let darkerSince = darkerSince ?? time
            self.darkerSince = darkerSince
            if time - darkerSince > holdSeconds {
                isGliding = true
                speed = 0
            }
        }
    }

    private mutating func follow(current: Double, level: Double, seconds: Double, elapsed: Double) {
        steady = seconds > 0 ? current + (level - current) * (1 - exp(-elapsed / seconds)) : level
    }

    private mutating func glide(current: Double, level: Double, elapsed: Double) {
        speed += (glideSpeed * glideSpeed * (level - current) - 2 * glideSpeed * speed) * elapsed
        let next = current + speed * elapsed
        steady = next
        if abs(next - level) < done {
            stopGliding()
        }
    }

    private mutating func stopGliding() {
        isGliding = false
        darkerSince = nil
        speed = 0
    }
}
