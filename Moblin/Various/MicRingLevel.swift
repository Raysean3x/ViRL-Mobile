import Foundation

private let quietDb = -50.0
private let greenDb = -15.0
private let peakDb = -1.0
private let peakHoldSeconds = 1.0
private let fallDbPerSecond = 22.0
private let greenHue = 0.36

struct MicRingLevel {
    private var value = -120.0
    private var peakTime: Double?

    mutating func hue(level: Float, time: Double, seconds: Double) -> Double? {
        let level = level.isFinite ? Double(level) : -120
        value = max(level, value - fallDbPerSecond * seconds)
        if level >= peakDb {
            peakTime = time
        }
        if let peakTime, time - peakTime < peakHoldSeconds {
            return 0
        }
        guard value > quietDb else {
            return nil
        }
        let loudness = min(max((value - greenDb) / (peakDb - greenDb), 0), 1)
        return greenHue * (1 - loudness)
    }
}
