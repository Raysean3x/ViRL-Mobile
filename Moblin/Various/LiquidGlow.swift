import Foundation

private let flowSeconds = 1.15
private let closeSeconds = 0.95
private let quickFlowSeconds = 0.8
private let quickDrainSeconds = 0.85
private let edgeSoftness = 0.24
private let longestSeconds = 14.0
private let deepest = 50.0

private func limited(_ value: Double) -> Double {
    min(max(value, 0), 1)
}

private func smooth(_ value: Double) -> Double {
    let value = limited(value)
    return value * value * (3 - 2 * value)
}

struct GlowStrength: Equatable {
    let seconds: Double
    let waves: Double

    init?(activity: SettingsVirlActivity, amount: Int) {
        switch activity {
        case .subscription, .bits:
            seconds = 4.5
            waves = 1
        case .gift:
            let size = limited(Double(amount - 1) / 19)
            seconds = 4.5 + 3.5 * size
            waves = 1 + 0.3 * size
        case .raid:
            seconds = 6
            waves = 1.15
        case .follow, .reward, .other:
            return nil
        }
    }
}

struct GlowFlow: Equatable {
    let front: Double
    let tail: Double
    let opacity: Double
}

struct GlowTiming: Equatable {
    let isQuick: Bool
    private(set) var closesAt: Double

    init(isQuick: Bool, seconds: Double) {
        self.isQuick = isQuick
        closesAt = isQuick ? quickFlowSeconds : seconds - closeSeconds
    }

    func end() -> Double {
        closesAt + (isQuick ? quickDrainSeconds : closeSeconds)
    }

    func isClosing(time: Double) -> Bool {
        time >= closesAt
    }

    mutating func extend(time: Double, seconds: Double) {
        guard !isQuick else {
            return
        }
        closesAt = max(closesAt, min(time + seconds, longestSeconds) - closeSeconds)
    }

    mutating func close(time: Double) {
        guard !isQuick else {
            return
        }
        closesAt = min(closesAt, time)
    }

    func flow(time: Double) -> GlowFlow {
        if isQuick {
            let front = 1.12 * limited(time / quickFlowSeconds) + 0.2 *
                limited((time - quickFlowSeconds) / 0.2)
            let tail = -edgeSoftness + 1.26 * smooth((time - quickFlowSeconds) / quickDrainSeconds)
            return GlowFlow(front: front, tail: tail, opacity: 1)
        }
        let closed = smooth((time - closesAt) / closeSeconds)
        let left = 1 - limited(time / flowSeconds)
        return GlowFlow(front: 1.4 * (1 - left * left) * (1 - closed), tail: -1, opacity: 1 - 0.35 * closed)
    }

    func stillOpacity(time: Double) -> Double {
        let closed = limited((time - closesAt) / (end() - closesAt))
        return limited(time / 0.3) * (1 - closed)
    }
}

struct GlowEdge {
    struct Point {
        let x: Double
        let y: Double
        let inwardX: Double
        let inwardY: Double
    }

    private(set) var points: [Point] = []

    init(width: Double, height: Double, radius: Double, startY: Double) {
        let radius = min(radius, width / 2, height / 2)
        let startY = min(max(startY, radius), height - radius)
        addLine(from: (width, startY), to: (width, height - radius), inward: (-1, 0))
        addCorner(center: (width - radius, height - radius), radius: radius, angle: 0)
        addLine(from: (width - radius, height), to: (radius, height), inward: (0, -1))
        addCorner(center: (radius, height - radius), radius: radius, angle: .pi / 2)
        addLine(from: (0, height - radius), to: (0, radius), inward: (1, 0))
        addCorner(center: (radius, radius), radius: radius, angle: .pi)
        addLine(from: (radius, 0), to: (width - radius, 0), inward: (0, 1))
        addCorner(center: (width - radius, radius), radius: radius, angle: -.pi / 2)
        addLine(from: (width, radius), to: (width, startY), inward: (-1, 0))
    }

    func depth(index: Int, time: Double, flow: GlowFlow, size: Double, phase: Double) -> Double {
        let around = Double(index) / Double(points.count)
        let distance = 2 * min(around, 1 - around)
        let turn = 2 * Double.pi * around
        var wave: Double = 1
        wave += 0.17 * sin(3 * turn + 1.1 * time + phase)
        wave += 0.11 * sin(6 * turn - 1.4 * time + 2 * phase)
        wave += 0.05 * sin(10 * turn + 1.9 * time)
        let ahead = (flow.front - distance - 0.14) / 0.1
        wave += 0.3 * exp(-ahead * ahead)
        let filled = smooth((flow.front - distance) / edgeSoftness)
            * smooth((distance - flow.tail) / edgeSoftness)
        return min(size * filled * wave, deepest)
    }

    func shine(index: Int, time: Double) -> Double {
        let around = Double(index) / Double(points.count)
        let shine = max(sin(4 * Double.pi * around - 1.2 * time), 0)
        return shine * shine
    }

    private mutating func addLine(from: (Double, Double), to: (Double, Double), inward: (Double, Double)) {
        let length = abs(to.0 - from.0) + abs(to.1 - from.1)
        let count = max(Int(length / 8), 1)
        for index in 0 ..< count {
            let part = Double(index) / Double(count)
            points.append(Point(x: from.0 + (to.0 - from.0) * part,
                                y: from.1 + (to.1 - from.1) * part,
                                inwardX: inward.0,
                                inwardY: inward.1))
        }
    }

    private mutating func addCorner(center: (Double, Double), radius: Double, angle: Double) {
        for index in 0 ..< 12 {
            let angle = angle + .pi / 2 * Double(index) / 12
            points.append(Point(x: center.0 + radius * cos(angle),
                                y: center.1 + radius * sin(angle),
                                inwardX: -cos(angle),
                                inwardY: -sin(angle)))
        }
    }
}
