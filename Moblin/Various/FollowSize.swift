import Foundation

private let settleSeconds = 1.2
private let smoothSeconds = 0.6
private let startChange = 0.16
private let stopChange = 0.05
private let changeInterval = 0.4
private let gapSeconds = 1.0

struct FollowSize {
    private(set) var startZoom: Double?
    private var wantedHeight = 0.0
    private var settleTime: Double?
    private var angle = 0.0
    private var latestTime = -Double.infinity
    private var latestChangeTime = 0.0
    private var changing = false

    mutating func reset() {
        self = FollowSize()
    }

    mutating func update(time: Double, height: Double, zoom: Double, limits: ClosedRange<Double>) -> Double? {
        guard height > 0.02, zoom > 0 else {
            return nil
        }
        let measured = log(height / zoom)
        if time - latestTime > gapSeconds {
            angle = measured
        } else {
            angle += (measured - angle) * min((time - latestTime) / smoothSeconds, 1)
        }
        latestTime = time
        guard startZoom != nil else {
            let settleTime = settleTime ?? time
            self.settleTime = settleTime
            if time - settleTime >= settleSeconds {
                wantedHeight = exp(angle) * zoom
                startZoom = zoom
            }
            return nil
        }
        let wanted = min(max(wantedHeight / exp(angle), limits.lowerBound), limits.upperBound)
        let change = abs(log(wanted / zoom))
        if change > startChange {
            changing = true
        } else if change < stopChange {
            changing = false
        }
        guard changing, time - latestChangeTime >= changeInterval else {
            return nil
        }
        latestChangeTime = time
        return wanted
    }
}
