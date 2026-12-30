import Foundation

private let defaultDelay = 0.15
private let lookAhead = 0.1
private let deadZone = 2.0
private let normalTangent = 0.73
private let jumpDegrees = 6.0
private let nudgeYawSpeed = 16.0
private let nudgePitchSpeed = 12.0
private let nudgeSeconds = 0.5
private let nudgePeriod = 2.3
private let nudgeRest = 0.4
private let longestWait = 3.0
private let wrongWayTurn = 15.0
private let wrongWayGrowth = 9.0
private let wrongWayTimes = 2
private let historySeconds = 4.0
private let searchSpeed = 22.0
private let searchTurn = 75.0
private let searchArrived = 3.0
private let leavingSpeed = 4.0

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
    var camera: String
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

struct FollowSteering: Codable, Equatable {
    var yaw: Double
    var pitch: Double
    var delay: Double
}

private struct SteeringSample {
    let age: Double
    let x: Double
    let y: Double
}

private struct SteeringNudge {
    let x: Double
    let y: Double
    let delay: Double?
}

private struct SteeringCheck {
    private var visibleSince: Double?
    private var startTime: Double?
    private var samples: [SteeringSample] = []
    private var nudges: [SteeringNudge] = []
    private var attempts = 0

    var running: Bool {
        startTime != nil
    }

    mutating func reset() {
        self = SteeringCheck()
    }

    mutating func interrupted() {
        visibleSince = nil
        startTime = nil
        samples = []
        nudges = []
    }

    func command(time: Double, zoom: Double) -> FollowCommand {
        guard let startTime else {
            return .stop
        }
        let age = time - startTime
        let direction = if age >= 0, age < nudgeSeconds {
            1.0
        } else if age >= 2 * nudgeSeconds, age < 3 * nudgeSeconds {
            -1.0
        } else {
            0.0
        }
        let speed = direction * nudgeDirection() * max(zoom, 0.3)
        return FollowCommand(yaw: speed * nudgeYawSpeed, pitch: speed * nudgePitchSpeed)
    }

    mutating func update(time: Double, x: Double, y: Double, zoom: Double) -> FollowSteering? {
        guard let startTime else {
            visibleSince = visibleSince ?? time
            if time - visibleSince! > min(nudgeRest * Double(attempts + 1), longestWait) {
                start(time: time)
            }
            return nil
        }
        let age = time - startTime
        samples.append(SteeringSample(age: age, x: x, y: y))
        guard age >= nudgePeriod else {
            return nil
        }
        guard let nudge = measure(zoom: max(zoom, 0.3)) else {
            interrupted()
            return nil
        }
        nudges.append(nudge)
        guard nudges.count == 2 else {
            samples = []
            self.startTime = time + nudgeRest
            return nil
        }
        defer {
            interrupted()
        }
        return conclude()
    }

    private mutating func start(time: Double) {
        startTime = time + nudgeRest
        attempts += 1
        samples = []
        nudges = []
    }

    private func nudgeDirection() -> Double {
        nudges.isEmpty ? 1 : -1
    }

    private func average(_ from: Double, _ to: Double) -> SteeringSample? {
        let selected = samples.filter { $0.age >= from && $0.age <= to }
        guard !selected.isEmpty else {
            return nil
        }
        let count = Double(selected.count)
        return SteeringSample(age: selected.map(\.age).reduce(0, +) / count,
                              x: selected.map(\.x).reduce(0, +) / count,
                              y: selected.map(\.y).reduce(0, +) / count)
    }

    private func measure(zoom: Double) -> SteeringNudge? {
        guard let before = average(-nudgeRest, 0.05),
              let middle = average(1.8 * nudgeSeconds, 2.2 * nudgeSeconds),
              let after = average(nudgePeriod - 0.3, nudgePeriod + 1)
        else {
            return nil
        }
        let driftX = (after.x - before.x) / (after.age - before.age)
        let driftY = (after.y - before.y) / (after.age - before.age)
        let movedX = middle.x - before.x - driftX * (middle.age - before.age)
        let movedY = middle.y - before.y - driftY * (middle.age - before.age)
        let scale = nudgeDirection() * nudgeSeconds * zoom
        let half = samples.first {
            $0.age > 0 && ($0.x - before.x - driftX * ($0.age - before.age)) / movedX > 0.5
        }
        return SteeringNudge(x: movedX / (scale * nudgeYawSpeed),
                             y: movedY / (scale * nudgePitchSpeed),
                             delay: half.map { $0.age - nudgeSeconds / 2 })
    }

    private func conclude() -> FollowSteering? {
        guard let yaw = agree(nudges[0].x, nudges[1].x), let pitch = agree(nudges[0].y, nudges[1].y) else {
            return nil
        }
        let delays = nudges.compactMap(\.delay)
        let delay = delays.isEmpty ? defaultDelay : delays.reduce(0, +) / Double(delays.count)
        return FollowSteering(yaw: -yaw, pitch: -pitch, delay: min(max(delay, 0.08), 0.45))
    }

    private func agree(_ first: Double, _ second: Double) -> Double? {
        guard first * second > 0, min(abs(first), abs(second)) > 0.3 else {
            return nil
        }
        let size = min(max((abs(first) + abs(second)) / 2, 0.6), 1.7)
        return first > 0 ? 1 / size : -1 / size
    }
}

private struct FollowSearch {
    private var targets: [Double]

    init(turned: Double, side: Double) {
        targets = [turned + side * searchTurn, turned - side * searchTurn, turned]
    }

    mutating func wantedSpeed(turned: Double) -> Double? {
        while let target = targets.first {
            let remaining = target - turned
            if abs(remaining) > searchArrived {
                return min(max(remaining * 2, -searchSpeed), searchSpeed)
            }
            targets.removeFirst()
        }
        return nil
    }
}

private struct FollowAxis {
    var responseDelay = defaultDelay
    private(set) var wrongWay = 0
    private var runStart: (error: Double, turned: Double)?
    private var speed = 0.0
    private var commands = FollowHistory()
    private var latestWorldAngle: FollowSample?
    private var subjectSpeed = 0.0
    private var error = 0.0
    private var angleTime = 0.0
    private(set) var worldTurned = 0.0
    private var latestTime: Double?

    mutating func observe(time: Double, angle: Double, target: Double) {
        error = angle - target
        angleTime = time
        checkWay()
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
        searching: Double = 0
    ) -> Double {
        let duration = min(max(time - (latestTime ?? time), 0), 0.2)
        var wanted = searching
        if visible {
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

    private mutating func checkWay() {
        guard let start = runStart, error * start.error > 0, speed * error > 0 else {
            runStart = (error, worldTurned)
            return
        }
        if abs(error) < abs(start.error) {
            runStart = (error, worldTurned)
        } else if abs(worldTurned - start.turned) > wrongWayTurn, abs(error - start.error) > wrongWayGrowth {
            wrongWay += 1
            runStart = nil
        }
    }

    func leavingSide() -> Double {
        let way = abs(subjectSpeed) > leavingSpeed ? subjectSpeed : error
        return way < 0 ? -1 : 1
    }

    mutating func forgetRun() {
        runStart = nil
    }

    mutating func forgetWrongWay() {
        wrongWay = 0
    }

    mutating func stop() {
        runStart = nil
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
    var steering: FollowSteering? {
        didSet {
            check.reset()
            pan.stop()
            tilt.stop()
            pan.forgetWrongWay()
            tilt.forgetWrongWay()
            pan.responseDelay = steering?.delay ?? defaultDelay
            tilt.responseDelay = steering?.delay ?? defaultDelay
        }
    }

    var learning: Bool {
        check.running
    }

    private var check = SteeringCheck()
    var searching: Bool {
        search != nil
    }

    private var checkedAgain = false
    private var search: FollowSearch?
    private var pan = FollowAxis()
    private var tilt = FollowAxis()
    private var view: FollowView?
    private var visible = false

    mutating func setView(_ view: FollowView) {
        if let current = self.view, current.camera != view.camera {
            stop()
        }
        self.view = view
    }

    mutating func observe(time: Double, aim: FollowPoint, target: FollowPoint) {
        guard let view else {
            return
        }
        visible = true
        search = nil
        let x = degrees((2 * aim.x - 1) * view.tangentX)
        let y = degrees((1 - 2 * aim.y) * view.tangentY)
        if steering == nil {
            if let learned = check.update(time: time, x: x, y: y, zoom: zoom(view)) {
                steering = learned
            }
            return
        }
        pan.observe(time: time, angle: x, target: degrees((2 * target.x - 1) * view.tangentX))
        tilt.observe(time: time, angle: y, target: degrees((1 - 2 * target.y) * view.tangentY))
        if !checkedAgain, max(pan.wrongWay, tilt.wrongWay) >= wrongWayTimes {
            checkedAgain = true
            steering = nil
        }
    }

    mutating func lost() {
        visible = false
        check.interrupted()
    }

    mutating func startSearch() {
        guard steering != nil, view != nil, !visible else {
            return
        }
        pan.forgetRun()
        tilt.forgetRun()
        search = FollowSearch(turned: pan.worldTurned, side: pan.leavingSide())
    }

    mutating func stop() {
        pan.stop()
        tilt.stop()
        search = nil
        check.interrupted()
        visible = false
    }

    mutating func step(time: Double) -> FollowCommand {
        guard let view else {
            return .stop
        }
        let zoom = zoom(view)
        guard let steering else {
            return check.command(time: time, zoom: zoom)
        }
        let searchingSpeed = search?.wantedSpeed(turned: pan.worldTurned)
        if searchingSpeed == nil {
            search = nil
        }
        let right = pan.step(time: time,
                             speedSetting: speed,
                             zoom: zoom,
                             visible: visible,
                             searching: searchingSpeed ?? 0)
        let up = tilt.step(time: time, speedSetting: speed, zoom: zoom, visible: visible)
        return FollowCommand(yaw: right * steering.yaw, pitch: up * steering.pitch)
    }

    private func zoom(_ view: FollowView) -> Double {
        min(max(max(view.tangentX, view.tangentY) / normalTangent, 0.1), 1)
    }

    private func degrees(_ tangent: Double) -> Double {
        atan(tangent) * 180 / .pi
    }
}
