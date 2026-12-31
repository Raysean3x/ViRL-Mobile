import Foundation

private let steadySeconds = 0.6
private let clearlyMore = 1.35
private let flat = 0.45

struct HeldOrientation {
    enum Side: Equatable {
        case upright
        case landscapeLeft
        case landscapeRight
    }

    private(set) var side: Side?
    private var candidate: Side?
    private var since = 0.0

    mutating func update(x: Double, y: Double, now: Double) -> Bool {
        guard let next = Self.find(x: x, y: y), next != side else {
            candidate = nil
            return false
        }
        guard next == candidate, side != nil else {
            candidate = next
            since = now
            if side == nil {
                side = next
                return true
            }
            return false
        }
        guard now - since >= steadySeconds else {
            return false
        }
        side = next
        candidate = nil
        return true
    }

    private static func find(x: Double, y: Double) -> Side? {
        guard (x * x + y * y).squareRoot() > flat else {
            return nil
        }
        if y < 0, -y > clearlyMore * abs(x) {
            return .upright
        } else if abs(x) > clearlyMore * abs(y) {
            return x < 0 ? .landscapeLeft : .landscapeRight
        } else {
            return nil
        }
    }
}
