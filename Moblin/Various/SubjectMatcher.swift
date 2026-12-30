import CoreGraphics
import Foundation

private let nearSeconds = 2.0
private let bridgeSeconds = 3.0
private let bridgeConfidence = 0.4
private let onlyPersonSeconds = 5.0
private let forgetSeconds = 10.0
private let crossingSeconds = 1.2
private let sameLook = 0.12
private let otherLook = 0.2
private let maturedCount = 4
private let settledCount = 24

struct SubjectCandidate {
    var box: CGRect
    var look: SubjectLook?
}

struct SubjectTrace {
    var box: CGRect
    var confidence: Double
    var look: SubjectLook?
}

enum SubjectMatch: Equatable {
    case found(Int)
    case bridged
    case none
}

struct SubjectMatcher {
    private(set) var box: CGRect?
    private var seenTime = 0.0
    private var placeTime = 0.0
    private var speedX = 0.0
    private var speedY = 0.0
    private var look: SubjectLook?
    private var usualSimilarity = 0.9
    private var lookCount = 0
    private var crossingTime = -Double.infinity
    private var returnBox: CGRect?
    private var returnTime = 0.0
    private var aloneTime: Double?
    private var isDoubtful = false

    mutating func reset() {
        self = SubjectMatcher()
    }

    mutating func start(candidate: SubjectCandidate, time: Double) {
        reset()
        accept(candidate: candidate, time: time)
    }

    func isLooking(time: Double) -> Bool {
        box != nil && time - seenTime < forgetSeconds
    }

    func expectedBox(time: Double) -> CGRect? {
        guard let box, time - placeTime < nearSeconds else {
            return nil
        }
        let ahead = (1 - exp(-2 * (time - placeTime))) / 2
        return box.offsetBy(dx: speedX * ahead, dy: speedY * ahead)
    }

    mutating func update(time: Double, candidates: [SubjectCandidate], trace: SubjectTrace?) -> SubjectMatch {
        guard box != nil else {
            return startWithLargest(candidates: candidates, time: time)
        }
        noteCrossing(candidates: candidates, time: time)
        if let index = realSubject(candidates: candidates, time: time) {
            jump(to: candidates[index], time: time)
            return .found(index)
        }
        if let expected = expectedBox(time: time) {
            if let index = near(expected: expected, candidates: candidates, trace: trace, time: time) {
                accept(candidate: candidates[index], time: time)
                return .found(index)
            }
            if let trace, canBridge(trace: trace, time: time) {
                move(to: trace.box, time: time)
                learn(from: trace.look)
                return .bridged
            }
            return .none
        }
        return findAgain(candidates: candidates, time: time)
    }

    private mutating func startWithLargest(candidates: [SubjectCandidate], time: Double) -> SubjectMatch {
        guard let index = candidates.indices.max(by: { area(candidates[$0].box) < area(candidates[$1].box) })
        else {
            return .none
        }
        start(candidate: candidates[index], time: time)
        return .found(index)
    }

    private func near(expected: CGRect,
                      candidates: [SubjectCandidate],
                      trace: SubjectTrace?,
                      time: Double) -> Int?
    {
        let isCrossing = time - crossingTime < crossingSeconds
        var best: (index: Int, cost: Double)?
        for (index, candidate) in candidates.enumerated() {
            let size: Double = max(expected.width, 0.05)
            let away = distance(candidate.box, expected) / size
            let sizeRatio: Double = candidate.box.width / max(expected.width, 0.001)
            guard away < 1 + 2 * (time - placeTime), sizeRatio > 0.4, sizeRatio < 2.5 else {
                continue
            }
            let difference = lookDifference(candidate.look)
            if isCrossing, difference > sameLook {
                continue
            }
            if difference > otherLook,
               !isSamePlace(candidate: candidate, away: away, trace: trace, time: time)
            {
                continue
            }
            var cost = away * 0.6 + max(difference, 0) * 5 + abs(log(sizeRatio)) * 0.5
            if let trace, trace.confidence > bridgeConfidence {
                cost -= overlap(candidate.box, trace.box) * 0.5
            }
            if cost < best?.cost ?? .infinity {
                best = (index, cost)
            }
        }
        return best?.index
    }

    private func isSamePlace(candidate: SubjectCandidate,
                             away: Double,
                             trace: SubjectTrace?,
                             time: Double) -> Bool
    {
        guard let trace, trace.confidence > bridgeConfidence else {
            return away < 0.3 && time - seenTime < 0.3
        }
        return away < 0.6 && overlap(candidate.box, trace.box) > 0.5 && lookDifference(trace.look) < otherLook
    }

    private mutating func realSubject(candidates: [SubjectCandidate], time: Double) -> Int? {
        guard isDoubtful, lookCount >= maturedCount else {
            return nil
        }
        let looks = candidates.map { $0.look == nil ? 1 : lookDifference($0.look) }
        guard let index = looks.indices.min(by: { looks[$0] < looks[$1] }), looks[index] < sameLook else {
            return nil
        }
        return isBack(candidate: candidates[index], time: time) ? index : nil
    }

    private mutating func isBack(candidate: SubjectCandidate, time: Double) -> Bool {
        defer {
            returnBox = candidate.box
            returnTime = time
        }
        guard let returnBox, time - returnTime < 0.4 else {
            return false
        }
        return distance(candidate.box, returnBox) < max(returnBox.width, 0.05)
    }

    private func canBridge(trace: SubjectTrace, time: Double) -> Bool {
        trace.confidence > bridgeConfidence
            && time - seenTime < bridgeSeconds
            && lookDifference(trace.look) < otherLook
    }

    private mutating func findAgain(candidates: [SubjectCandidate], time: Double) -> SubjectMatch {
        let away = time - seenTime
        guard lookCount >= maturedCount, away < forgetSeconds else {
            return startWithLargest(candidates: candidates, time: time)
        }
        aloneTime = candidates.count == 1 ? aloneTime ?? time : nil
        let looks = candidates.indices.map { lookDifference(candidates[$0].look) }
        guard let index = candidates.indices.min(by: { looks[$0] < looks[$1] }) else {
            returnBox = nil
            return .none
        }
        let isOnlyPerson = away > onlyPersonSeconds && aloneTime.map { time - $0 > 1 } ?? false
        guard looks[index] < sameLook || isOnlyPerson else {
            returnBox = nil
            return .none
        }
        guard isBack(candidate: candidates[index], time: time) else {
            return .none
        }
        jump(to: candidates[index], time: time)
        return .found(index)
    }

    private mutating func jump(to candidate: SubjectCandidate, time: Double) {
        box = nil
        speedX = 0
        speedY = 0
        accept(candidate: candidate, time: time)
    }

    private mutating func accept(candidate: SubjectCandidate, time: Double) {
        move(to: candidate.box, time: time)
        seenTime = time
        aloneTime = nil
        learn(from: candidate.look)
    }

    private mutating func learn(from newLook: SubjectLook?) {
        guard let newLook else {
            return
        }
        guard let look else {
            look = newLook
            lookCount = 1
            return
        }
        let similarity = look.similarity(to: newLook)
        let isSame = usualSimilarity - similarity < otherLook
        isDoubtful = lookCount >= maturedCount && !isSame
        guard !isDoubtful else {
            self.look?.learn(from: newLook, part: 0.004)
            return
        }
        returnBox = nil
        let part = lookCount < maturedCount ? 0.25 : lookCount < settledCount ? 0.06 : 0.01
        self.look?.learn(from: newLook, part: Float(part))
        usualSimilarity = max(usualSimilarity + (similarity - usualSimilarity) * part, 0.6)
        lookCount += 1
    }

    private mutating func move(to newBox: CGRect, time: Double) {
        if let box {
            let elapsed = max(time - placeTime, 0.02)
            let part = min(elapsed / 0.25, 1)
            if elapsed < 1 {
                speedX += ((newBox.midX - box.midX) / elapsed - speedX) * part
                speedY += ((newBox.midY - box.midY) / elapsed - speedY) * part
            }
        }
        box = newBox
        placeTime = time
    }

    private mutating func noteCrossing(candidates: [SubjectCandidate], time: Double) {
        guard let expected = expectedBox(time: time) else {
            return
        }
        let close = candidates.filter { distance($0.box, expected) < max(expected.width, 0.05) * 1.6 }
        if close.count > 1 {
            crossingTime = time
        }
    }

    private func lookDifference(_ other: SubjectLook?) -> Double {
        guard let look, let other, lookCount >= maturedCount else {
            return 0
        }
        return usualSimilarity - look.similarity(to: other)
    }

    private func area(_ box: CGRect) -> Double {
        box.width * box.height
    }

    private func distance(_ first: CGRect, _ second: CGRect) -> Double {
        hypot(first.midX - second.midX, first.midY - second.midY)
    }

    private func overlap(_ first: CGRect, _ second: CGRect) -> Double {
        let both = first.intersection(second)
        guard !both.isNull else {
            return 0
        }
        return area(both) / max(area(first) + area(second) - area(both), 0.0001)
    }
}
