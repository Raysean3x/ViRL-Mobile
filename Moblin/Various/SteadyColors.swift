import Foundation

private let holdSeconds = 1.3
private let settleSeconds = 2.0
private let lensSeconds = 0.5
private let keepSeconds = 3.0
private let glideSpeed = 1.8
private let noticeable = 0.04
private let done = 0.01
private let largest = 0.6

struct SteadyColorsGains: Equatable {
    var red: Double
    var blue: Double

    func minus(_ other: SteadyColorsGains) -> SteadyColorsGains {
        SteadyColorsGains(red: red - other.red, blue: blue - other.blue)
    }

    func plus(_ other: SteadyColorsGains, part: Double = 1) -> SteadyColorsGains {
        SteadyColorsGains(red: red + other.red * part, blue: blue + other.blue * part)
    }

    func size() -> Double {
        max(abs(red), abs(blue))
    }
}

struct SteadyColorsCorrection: Equatable {
    let red: Double
    let green: Double
    let blue: Double
}

struct SteadyColors {
    private var samples: [(time: Double, gains: SteadyColorsGains)] = []
    private var steady: SteadyColorsGains?
    private var speed = SteadyColorsGains(red: 0, blue: 0)
    private var awaySince: Double?
    private var isGliding = false
    private var latestTime: Double?
    private var startTime: Double?
    private var lensTime = -Double.infinity

    mutating func reset() {
        self = SteadyColors()
    }

    mutating func lensChanged(time: Double) {
        if let latest = samples.last, abs(time - lensTime) >= lensSeconds {
            let before = gains(time: time - lensSeconds)
            steady = steady?.plus(latest.gains.minus(before))
            samples = [latest]
            awaySince = nil
        }
        lensTime = time
    }

    mutating func add(red: Double, green: Double, blue: Double, time: Double) {
        guard red > 0, green > 0, blue > 0 else {
            return
        }
        let gains = SteadyColorsGains(red: log(red / green), blue: log(blue / green))
        if let latest = samples.last, abs(time - lensTime) < lensSeconds {
            let change = gains.minus(latest.gains)
            samples = samples.map { ($0.time, $0.gains.plus(change)) }
            steady = steady?.plus(change)
        }
        samples.append((time, gains))
        while samples.count > 1, samples[1].time < time - keepSeconds {
            samples.removeFirst()
        }
        startTime = startTime ?? time
    }

    mutating func update(time: Double) -> SteadyColorsCorrection? {
        guard let startTime, let latest = samples.last else {
            return nil
        }
        let time = abs(time - latest.time) > keepSeconds && time < latest.time ? latest.time : time
        let automatic = gains(time: time)
        let elapsed = min(max(time - (latestTime ?? time), 0), 0.2)
        latestTime = time
        guard let current = steady, time - startTime > settleSeconds else {
            steady = automatic
            return nil
        }
        let away = automatic.minus(current)
        updateGliding(time: time, away: away.size())
        guard isGliding else {
            if awaySince == nil {
                steady = current.plus(away, part: min(elapsed * 0.5, 1))
            }
            return correction(automatic: automatic)
        }
        let pull = away.plus(speed, part: -2 / glideSpeed)
        speed = speed.plus(pull, part: glideSpeed * glideSpeed * elapsed)
        steady = current.plus(speed, part: elapsed)
        return correction(automatic: automatic)
    }

    private mutating func updateGliding(time: Double, away: Double) {
        if isGliding {
            if away < done, speed.size() < done {
                isGliding = false
                awaySince = nil
            }
            return
        }
        guard away > noticeable else {
            awaySince = nil
            return
        }
        let awaySince = awaySince ?? time
        self.awaySince = awaySince
        if time - awaySince > holdSeconds {
            isGliding = true
            speed = SteadyColorsGains(red: 0, blue: 0)
        }
    }

    private func gains(time: Double) -> SteadyColorsGains {
        guard let index = samples.lastIndex(where: { $0.time <= time }) else {
            return samples[0].gains
        }
        guard index + 1 < samples.count else {
            return samples[index].gains
        }
        let from = samples[index]
        let to = samples[index + 1]
        let part = min((time - from.time) / max(to.time - from.time, 0.001), 1)
        return from.gains.plus(to.gains.minus(from.gains), part: part)
    }

    private func correction(automatic: SteadyColorsGains) -> SteadyColorsCorrection? {
        guard let difference = steady?.minus(automatic), difference.size() > 0.001 else {
            return nil
        }
        let red = exp(min(max(difference.red, -largest), largest))
        let blue = exp(min(max(difference.blue, -largest), largest))
        let brightness = red * 0.2126 + 0.7152 + blue * 0.0722
        return SteadyColorsCorrection(red: red / brightness, green: 1 / brightness, blue: blue / brightness)
    }
}
