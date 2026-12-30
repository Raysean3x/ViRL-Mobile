import Foundation

private let nightLevel = 4.6
private let dayLevel = 6.0
private let persistSeconds = 4.0

struct NightDetector {
    private(set) var isNight = false
    private var changeTime: Double?

    static func level(iso: Double, exposure: Double, aperture: Double, bias: Double) -> Double? {
        guard iso > 0, exposure > 0, aperture > 0 else {
            return nil
        }
        return log2(aperture * aperture / exposure) - log2(iso / 100) + bias
    }

    mutating func update(time: Double, level: Double) -> Bool {
        let wanted = isNight ? level < dayLevel : level < nightLevel
        guard wanted != isNight else {
            changeTime = nil
            return isNight
        }
        let changeTime = changeTime ?? time
        self.changeTime = changeTime
        if time - changeTime >= persistSeconds {
            isNight = wanted
            self.changeTime = nil
        }
        return isNight
    }

    mutating func reset() {
        self = NightDetector()
    }
}
