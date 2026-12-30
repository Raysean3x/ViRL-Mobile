import Foundation

private let holdSeconds = 0.8
private let forgetSeconds = 0.45
private let restSeconds = 2.0
private let smallestHand = 0.035
private let steadiness = 0.9

enum HandSign {
    case palm
    case peace
}

enum HandFinger: CaseIterable {
    case index
    case middle
    case ring
    case little
}

struct HandPoint: Equatable {
    var x: Double
    var y: Double

    func distance(_ other: HandPoint) -> Double {
        hypot(x - other.x, y - other.y)
    }
}

struct HandFingerPoints {
    var base: HandPoint
    var middle: HandPoint
    var tip: HandPoint
}

struct HandShape {
    var wrist: HandPoint
    var thumbTip: HandPoint?
    var fingers: [HandFinger: HandFingerPoints]

    func size() -> Double {
        guard let middle = fingers[.middle] else {
            return 0
        }
        return wrist.distance(middle.base)
    }

    func sign() -> HandSign? {
        let size = size()
        guard size >= smallestHand,
              let index = fingers[.index], let middle = fingers[.middle],
              let ring = fingers[.ring], let little = fingers[.little],
              wrist.y - middle.base.y > 0.7 * size,
              isStraight(index), isStraight(middle)
        else {
            return nil
        }
        let gap = index.tip.distance(middle.tip)
        if isStraight(ring), isStraight(little) {
            guard let thumbTip, index.tip.distance(little.tip) > 0.7 * size,
                  thumbTip.distance(little.base) > 0.9 * size
            else {
                return nil
            }
            return .palm
        }
        if isCurled(ring), isCurled(little), gap > 0.3 * size {
            return .peace
        }
        return nil
    }

    private func isStraight(_ finger: HandFingerPoints) -> Bool {
        let reach = wrist.distance(finger.tip)
        return reach > 1.2 * wrist.distance(finger.middle) && reach > 1.5 * wrist.distance(finger.base)
            && finger.tip.y < finger.base.y
    }

    private func isCurled(_ finger: HandFingerPoints) -> Bool {
        wrist.distance(finger.tip) < 1.1 * wrist.distance(finger.middle)
    }
}

struct HandSignDetector {
    private var sign: HandSign?
    private var place = HandPoint(x: 0, y: 0)
    private var startTime = 0.0
    private var latestTime = 0.0
    private var seen = 0
    private var done = false
    private var restUntil = 0.0

    mutating func update(time: Double, hand: HandShape?) -> HandSign? {
        guard let hand, let sign = hand.sign() else {
            if time - latestTime > forgetSeconds {
                sign = nil
                done = false
            }
            return nil
        }
        let moved = hand.wrist.distance(place) > steadiness * hand.size()
        if sign != self.sign || time - latestTime > forgetSeconds || (moved && !done) {
            done = done && sign == self.sign && time - latestTime <= forgetSeconds
            self.sign = sign
            place = hand.wrist
            startTime = time
            seen = 0
        }
        latestTime = time
        seen += 1
        guard !done, time >= restUntil, seen >= 3, time - startTime >= holdSeconds else {
            return nil
        }
        done = true
        restUntil = time + restSeconds
        return sign
    }

    mutating func reset() {
        self = HandSignDetector()
    }
}
