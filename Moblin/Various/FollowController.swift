import Foundation

private let responseDelay = 0.15
private let lookAhead = 0.1
private let deadZone = 2.0
private let normalTangent = 0.73
private let jumpDegrees = 6.0
private let tiltCheckSpeed = 10.0
private let tiltCheckPhase = 0.45
private let tiltCheckAttempts = 3
private let historySeconds = 4.0

enum FollowSpeed: String, Codable, CaseIterable {
    case slow
    case medium
    case fast

    init(from decoder: any Decoder) throws {
        self = try FollowSpeed(rawValue: decoder.singleValueContainer().decode(String.self)) ?? .medium
    }

    fileprivate func gain() -> Double {
        switch self {
        case .slow:
            1.3
        case .medium:
            2.2
        case .fast:
            3.0
        }
    }

    fileprivate func feedForward() -> Double {
        switch self {
        case .slow:
            0.5
        case .medium:
            0.7
        case .fast:
            0.8
        }
    }

    fileprivate func maximumSpeed() -> Double {
        switch self {
        case .slow:
            30
        case .medium:
            60
        case .fast:
            90
        }
    }

    fileprivate func acceleration() -> Double {
        switch self {
        case .slow:
            60
        case .medium:
            180
        case .fast:
            300
        }
    }
}

struct FollowPoint: Equatable {
    var x: Double
    var y: Double
}

struct FollowView: Equatable {
    var tangentX: Double
    var tangentY: Double
    var mirrored: Bool
    var front: Bool
}

struct FollowCommand: Equatable {
    var yaw: Double
    var pitch: Double

    static let stop = FollowCommand(yaw: 0, pitch: 0)
}

private struct FollowSample {
    let time: Double
    let value: Double
}

private struct FollowHistory {
    private var samples: [FollowSample] = []

    mutating func add(time: Double, value: Double) {
        samples.append(FollowSample(time: time, value: value))
        samples.removeAll { $0.time < time - historySeconds }
    }

    func turned(from: Double, to: Double) -> Double {
        var total = 0.0
        for (index, sample) in samples.enumerated() {
            let end = index + 1 < samples.count ? samples[index + 1].time : to
            let duration = min(end, to) - max(sample.time, from)
            if duration > 0 {
                total += sample.value * duration
            }
        }
        return total
    }

    mutating func removeAll() {
        samples.removeAll()
    }
}

private struct TiltCheck {
    private var visibleSince: Double?
    private var startTime: Double?
    private var nextTime = 0.0
    private var attempts = 0
    private var angles: [Double?] = [nil, nil, nil]

    mutating func reset() {
        self = TiltCheck()
    }

    mutating func interrupted() {
        visibleSince = nil
        startTime = nil
    }

    func speed(time: Double, zoom: Double) -> Double {
        guard let startTime else {
            return 0
        }
        let age = time - startTime
        let speed = tiltCheckSpeed * max(zoom, 0.3)
        if age < tiltCheckPhase {
            return speed
        } else if age < 2 * tiltCheckPhase {
            return -speed
        } else {
            return 0
        }
    }

    mutating func update(time: Double, angle: Double, zoom: Double) -> Bool? {
        guard let startTime else {
            visibleSince = visibleSince ?? time
            if time - visibleSince! > 0.5, time > nextTime, attempts < tiltCheckAttempts {
                startTime = time
                attempts += 1
                angles = [nil, nil, nil]
            }
            return nil
        }
        let age = time - startTime - responseDelay
        for index in angles.indices where angles[index] == nil && age >= Double(index) * tiltCheckPhase {
            angles[index] = angle
        }
        guard let first = angles[0], let second = angles[1], let third = angles[2] else {
            return nil
        }
        self.startTime = nil
        nextTime = time + 3
        let response = (second - first) - (third - second)
        let expected = 2 * tiltCheckSpeed * max(zoom, 0.3) * tiltCheckPhase
        guard abs(response) > expected * 0.35 else {
            return nil
        }
        return response > 0
    }
}

private struct FollowAxis {
    private var speed = 0.0
    private var commands = FollowHistory()
    private var latestWorldAngle: FollowSample?
    private var subjectSpeed = 0.0
    private var error = 0.0
    private var angleTime = 0.0
    private var worldTurned = 0.0
    private var latestTime: Double?

    mutating func observe(time: Double, angle: Double, target: Double) {
        error = angle - target
        angleTime = time
        let turnedSince = commands.turned(from: time - responseDelay, to: latestTime ?? time)
        let world = worldTurned - turnedSince + angle
        if let latest = latestWorldAngle, time > latest.time {
            let duration = time - latest.time
            let raw = (world - latest.value) / duration
            if abs(world - latest.value) < jumpDegrees, duration < 0.4 {
                subjectSpeed += (raw - subjectSpeed) * min(duration / 0.25, 1)
            } else {
                subjectSpeed = 0
            }
        }
        latestWorldAngle = FollowSample(time: time, value: world)
    }

    mutating func step(
        time: Double,
        speedSetting: FollowSpeed,
        zoom: Double,
        visible: Bool,
        fixedSpeed: Double? = nil
    ) -> Double {
        let duration = min(max(time - (latestTime ?? time), 0), 0.2)
        var wanted = 0.0
        if let fixedSpeed {
            wanted = fixedSpeed
        } else if visible {
            let turned = commands.turned(from: angleTime - responseDelay, to: time - responseDelay)
            let pending = commands.turned(from: time - responseDelay, to: time)
            let age = time - angleTime + lookAhead
            let speed = abs(subjectSpeed) > 2 * zoom ? subjectSpeed : 0
            let remaining = error - turned - pending * 0.5 + speed * age * speedSetting.feedForward()
            wanted = speed * speedSetting.feedForward()
                + softDeadZone(remaining, deadZone * zoom) * speedSetting.gain()
            let limit = speedSetting.maximumSpeed()
            wanted = min(max(wanted, -limit), limit)
        }
        let step = speedSetting.acceleration() * (visible ? 1 : 1.5) * duration
        let previous = speed
        speed += min(max(wanted - speed, -step), step)
        worldTurned += previous * duration
        latestTime = time
        commands.add(time: time, value: speed)
        return speed
    }

    mutating func stop() {
        speed = 0
        subjectSpeed = 0
        latestWorldAngle = nil
        error = 0
        commands.removeAll()
    }

    private func softDeadZone(_ value: Double, _ zone: Double) -> Double {
        if value > zone {
            value - zone
        } else if value < -zone {
            value + zone
        } else {
            0
        }
    }
}

struct FollowController {
    var speed: FollowSpeed = .medium
    var panReversed = false
    var tiltReversed: Bool? {
        didSet {
            tiltCheck.reset()
        }
    }

    private var tiltCheck = TiltCheck()
    private var pan = FollowAxis()
    private var tilt = FollowAxis()
    private var view: FollowView?
    private var visible = false

    mutating func setView(_ view: FollowView) {
        if let current = self.view, current.front != view.front || current.mirrored != view.mirrored {
            stop()
        }
        self.view = view
    }

    mutating func observe(time: Double, aim: FollowPoint, target: FollowPoint) {
        guard let view else {
            return
        }
        visible = true
        let side = view.mirrored ? -1.0 : 1.0
        pan.observe(time: time,
                    angle: side * degrees((2 * aim.x - 1) * view.tangentX),
                    target: side * degrees((2 * target.x - 1) * view.tangentX))
        let angle = degrees((1 - 2 * aim.y) * view.tangentY)
        tilt.observe(time: time,
                     angle: angle,
                     target: degrees((1 - 2 * target.y) * view.tangentY))
        if tiltReversed == nil, let reversed = tiltCheck.update(time: time, angle: angle, zoom: zoom(view)) {
            tilt.stop()
            tiltReversed = reversed
        }
    }

    mutating func lost() {
        visible = false
        tiltCheck.interrupted()
    }

    mutating func stop() {
        pan.stop()
        tilt.stop()
        tiltCheck.interrupted()
        visible = false
    }

    mutating func step(time: Double) -> FollowCommand {
        guard let view else {
            return .stop
        }
        let zoom = zoom(view)
        let right = pan.step(time: time, speedSetting: speed, zoom: zoom, visible: visible)
        let fixedSpeed = tiltReversed == nil ? tiltCheck.speed(time: time, zoom: zoom) : nil
        let up = tilt.step(time: time,
                           speedSetting: speed,
                           zoom: zoom,
                           visible: visible,
                           fixedSpeed: fixedSpeed)
        let isTiltReversed = (tiltReversed ?? false) != view.front
        return FollowCommand(yaw: panReversed ? right : -right, pitch: isTiltReversed ? -up : up)
    }

    private func zoom(_ view: FollowView) -> Double {
        min(max(max(view.tangentX, view.tangentY) / normalTangent, 0.1), 1)
    }

    private func degrees(_ tangent: Double) -> Double {
        atan(tangent) * 180 / .pi
    }
}
