import Foundation

private let pullStart = 0.5
private let pullEnd = 1.42
private let hitTime = 1.8
private let explosionSeconds = 1.3
private let waveSeconds = 1.1

private func limited(_ value: Double) -> Double {
    min(max(value, 0), 1)
}

private func smooth(_ from: Double, _ to: Double, _ time: Double) -> Double {
    let part = limited((time - from) / (to - from))
    return part * part * (3 - 2 * part)
}

private func smoother(_ from: Double, _ to: Double, _ time: Double) -> Double {
    let part = limited((time - from) / (to - from))
    return part * part * part * (part * (part * 6 - 15) + 10)
}

private func square(_ from: Double, _ to: Double, _ time: Double) -> Double {
    let part = limited((time - from) / (to - from))
    return part * part
}

private func outCubic(_ from: Double, _ to: Double, _ time: Double) -> Double {
    let left = 1 - limited((time - from) / (to - from))
    return 1 - left * left * left
}

private func mixed(_ from: Double, _ to: Double, _ part: Double) -> Double {
    from + (to - from) * part
}

private func bump(_ center: Double, _ width: Double, _ time: Double) -> Double {
    let away = (time - center) / width
    return exp(-away * away)
}

struct LiquidUniforms {
    var size = SIMD2<Float>(1, 1)
    var time: Float = 0
    var level: Float = 0
    var swell = SIMD4<Float>(0, 0, 0.4, 0)
    var drops = SIMD4<Float>(0, 0, 0, 0)
    var tint = SIMD4<Float>(0, 0, 1, 0)
    var tintColor = SIMD4<Float>(0, 0, 0, 1)
    var pull = SIMD4<Float>(0, 0, 0, 0)
    var burst = SIMD4<Float>(0, 0, 0, 0)
}

struct LiquidStage {
    struct Splash {
        let x: Double
        let height: Double
        let start: Double
    }

    struct Tint {
        let x: Double
        let color: SlideColor
        let start: Double
    }

    private var levelFrom = -0.05
    private var levelTo = -0.05
    private var levelStart = 0.0
    private var levelSeconds = 1.0
    private var splash: Splash?
    private var tint: Tint?
    private var waveStart: Double?
    private(set) var leaveStart: Double?
    private var orb = SIMD2<Double>(0, 0.436)
    private var button = SIMD2<Double>(0.614, 0.827)

    static let hitSeconds = hitTime
    static let leaveSeconds = 4.6

    func level(time: Double) -> Double {
        mixed(levelFrom, levelTo, smoother(levelStart, levelStart + levelSeconds, time))
    }

    mutating func rise(to level: Double, seconds: Double, time: Double) {
        levelFrom = self.level(time: time)
        levelTo = level
        levelStart = time
        levelSeconds = seconds
    }

    mutating func splash(x: Double, height: Double, time: Double) {
        splash = Splash(x: x, height: height, start: time)
    }

    mutating func drop(x: Double, color: SlideColor, time: Double) {
        tint = Tint(x: x, color: color, start: time)
        splash(x: x, height: 0.34, time: time)
    }

    mutating func wave(time: Double) {
        waveStart = time
    }

    mutating func leave(orb: SIMD2<Double>, button: SIMD2<Double>, time: Double) {
        self.orb = orb
        self.button = button
        leaveStart = time
    }

    mutating func burst(x: Double, y: Double, time: Double) {
        orb = SIMD2(x, y)
        button = SIMD2(x, y)
        leaveStart = time - hitTime
    }

    func isCovered(time: Double) -> Bool {
        leaveStart.map { time < $0 + pullStart } ?? true
    }

    func isDone(time: Double) -> Bool {
        leaveStart.map { time > $0 + hitTime + explosionSeconds } ?? false
    }

    func uniforms(width: Double, height: Double, time: Double) -> LiquidUniforms {
        var uniforms = LiquidUniforms()
        let edge = height / min(width, height)
        let level = level(time: time)
        let surface = edge * (1 - 2 * level)
        uniforms.size = SIMD2(Float(width), Float(height))
        uniforms.time = Float(time)
        uniforms.level = Float(level)
        uniforms.swell.w = Float(0.05 * sin(time * 1.1))
        applySplash(uniforms: &uniforms, surface: surface, time: time)
        applyWave(uniforms: &uniforms, wide: width / min(width, height), edge: edge, time: time)
        if let tint, time - tint.start < 2.2 {
            let age = max(time - tint.start, 0)
            uniforms.tint = SIMD4(Float(tint.x), Float(surface + 0.25), Float(0.25 + 1.1 * age),
                                  Float(1 - smooth(0.8, 2.2, age)))
            uniforms.tintColor = SIMD4(Float(tint.color.red), Float(tint.color.green),
                                       Float(tint.color.blue), 1)
        }
        applyLeave(uniforms: &uniforms, time: time)
        return uniforms
    }

    private func applySplash(uniforms: inout LiquidUniforms, surface: Double, time: Double) {
        guard let splash, time > splash.start, time < splash.start + 1.3 else {
            return
        }
        let age = time - splash.start
        uniforms.swell.x = Float(splash.height * sin(8.5 * age) * exp(-3.1 * age))
        uniforms.swell.y = Float(splash.x)
        uniforms.swell.z = Float(0.2 + 0.75 * age)
        uniforms.drops = SIMD4(Float(splash.x), Float(surface + 0.05), Float(age),
                               Float(min(splash.height * 2.4, 1)))
    }

    private func applyWave(uniforms: inout LiquidUniforms, wide: Double, edge: Double, time: Double) {
        guard let waveStart, time > waveStart, time < waveStart + waveSeconds else {
            return
        }
        let part = (time - waveStart) / waveSeconds
        uniforms.swell = SIMD4(Float(1.35 * edge * sin(.pi * part)),
                               Float((wide + 0.8) * (2.1 * part - 1)),
                               0.62,
                               0)
    }

    private func applyLeave(uniforms: inout LiquidUniforms, time: Double) {
        guard let leaveStart else {
            return
        }
        let age = time - leaveStart
        if age > pullStart {
            uniforms.pull = SIMD4(Float(orb.x), Float(orb.y),
                                  Float(smoother(pullStart, pullEnd, age)), Float(max(age, 0.01)))
        }
        if age > hitTime {
            uniforms.burst = SIMD4(Float(button.x), Float(button.y),
                                   Float(min(age - hitTime, explosionSeconds)), 1)
        }
    }
}

struct OrbPose: Equatable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let stretch: Double
    let squeeze: Double
    let angle: Double
    let redness: Double
    let glow: Double
    let labelOpacity: Double
    let isVisible: Bool

    init(age: Double, from: CGRect, to: CGPoint, size: Double) {
        let small = outCubic(0.12, 0.42, age)
        let press = 1 - 0.07 * sin(.pi * limited(age / 0.16))
        let beat = bump(0.54, 0.06, age)
        let swallow = smooth(0.9, pullEnd, age)
        let pop = bump(1.44, 0.07, age)
        let windUp = sin(.pi * limited((age - 1.48) / 0.16))
        let flight = square(1.62, hitTime, age)
        let back: Double = atan2(Double(to.y - from.midY), Double(to.x - from.midX))
        x = mixed(from.midX, to.x, flight) - cos(back) * size * windUp
        y = mixed(from.midY, to.y, flight) - sin(back) * size * windUp
        width = mixed(from.width, size, small)
        height = mixed(from.height, size, small)
        let scale = press * (1 + 0.34 * beat + 0.35 * swallow + 0.45 * pop) * mixed(1, 0.8, flight)
        let speed = 0.9 * sin(.pi * limited((age - 1.6) / 0.22))
        stretch = scale * (1 + speed)
        squeeze = scale * (1 - 0.35 * speed)
        angle = age > 1.5 ? back : 0
        redness = small
        glow = small * (0.35 + 0.5 * swallow + 0.5 * pop + 0.3 * beat)
        labelOpacity = 1 - smooth(0.1, 0.2, age)
        isVisible = age < hitTime
    }
}
