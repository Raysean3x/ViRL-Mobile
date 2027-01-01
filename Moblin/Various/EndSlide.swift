import Foundation

private let leaveSeconds = 0.45
private let pink = SlideColor(red: 0.94, green: 0.243, blue: 0.627)
private let red = SlideColor(red: 1, green: 0.188, blue: 0.243)

struct SlideColor: Equatable {
    let red: Double
    let green: Double
    let blue: Double

    func mixed(with other: SlideColor, part: Double) -> SlideColor {
        SlideColor(red: red + (other.red - red) * part,
                   green: green + (other.green - green) * part,
                   blue: blue + (other.blue - blue) * part)
    }
}

enum EndSlide: Equatable {
    case idle
    case sliding(progress: Double)
    case leaving(from: Double, since: Date)
    case blocked

    static let leaveNanoseconds = UInt64(leaveSeconds * 1_000_000_000)

    static func canStart(x: Double, width: Double) -> Bool {
        x <= min(72, width * 0.45)
    }

    static func progress(startX: Double, x: Double, width: Double) -> Double {
        min(max((x - startX) / max(width - startX - 24, 90), 0), 1)
    }

    static func color(progress: Double, start: SlideColor) -> SlideColor {
        switch progress {
        case ..<0.3:
            start
        case ..<0.6:
            start.mixed(with: pink, part: (progress - 0.3) / 0.3)
        case ..<0.88:
            pink.mixed(with: red, part: (progress - 0.6) / 0.28)
        default:
            red
        }
    }

    static func wave(y: Double, time: Double, progress: Double, phase: Double) -> Double {
        let size = 3 + 5 * sin(.pi * progress)
        let big = size * sin(4.2 * y + 5 * time + phase)
        let small = 0.5 * size * sin(9 * y - 7 * time + phase)
        let bulge = 10 * sin(.pi * y) * min(6 * progress, 1)
        return big + small + bulge
    }

    func isActive() -> Bool {
        switch self {
        case .idle, .blocked:
            false
        case .sliding, .leaving:
            true
        }
    }

    func isLeaving() -> Bool {
        if case .leaving = self {
            true
        } else {
            false
        }
    }

    func progress(now: Date) -> Double {
        switch self {
        case .idle, .blocked:
            return 0
        case let .sliding(progress):
            return progress
        case let .leaving(from, since):
            let left = 1 - min(max(now.timeIntervalSince(since) / leaveSeconds, 0), 1)
            return from * left * left
        }
    }
}
