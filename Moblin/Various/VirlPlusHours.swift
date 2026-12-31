import Foundation

struct VirlPlusHours: Codable, Equatable {
    static let freeSeconds = 5 * 3600
    var month: String = ""
    var seconds: Int = 0

    init() {}

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        month = container.decode(.month, String.self, "")
        seconds = container.decode(.seconds, Int.self, 0)
    }

    static func month(of date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)"
    }

    mutating func add(seconds count: Int, month now: String) {
        if month != now {
            month = now
            seconds = 0
        }
        seconds += max(count, 0)
    }

    func secondsLeft(month now: String) -> Int {
        month == now ? max(Self.freeSeconds - seconds, 0) : Self.freeSeconds
    }
}

struct VirlPlusClock {
    private var last: ContinuousClock.Instant?

    mutating func tick(isCounting: Bool, now: ContinuousClock.Instant) -> Int {
        guard isCounting else {
            last = nil
            return 0
        }
        guard let last else {
            last = now
            return 0
        }
        let seconds = Int(last.duration(to: now).components.seconds)
        guard seconds > 0 else {
            return 0
        }
        self.last = last + .seconds(seconds)
        return min(seconds, 60)
    }
}
