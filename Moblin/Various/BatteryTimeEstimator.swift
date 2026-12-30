struct BatteryTimeEstimator {
    private struct Step {
        let seconds: Double
        let level: Double
    }

    private var steps: [Step] = []
    private var level: Double?

    mutating func reset() {
        steps = []
        level = nil
    }

    mutating func update(level newLevel: Double, seconds: Double) {
        guard newLevel >= 0 else {
            reset()
            return
        }
        guard let level else {
            level = newLevel
            return
        }
        if newLevel > level {
            reset()
        } else if newLevel < level {
            steps.append(Step(seconds: seconds, level: newLevel))
            if steps.count > 6 {
                steps.removeFirst()
            }
        }
        self.level = newLevel
    }

    func secondsLeft(seconds: Double) -> Double? {
        guard let first = steps.first, let last = steps.last, last.seconds > first.seconds else {
            return nil
        }
        let secondsPerLevel = (last.seconds - first.seconds) / (first.level - last.level)
        return max(last.level * secondsPerLevel - (seconds - last.seconds), 0)
    }
}
