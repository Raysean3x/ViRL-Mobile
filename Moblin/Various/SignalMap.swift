import Foundation

private let cellDegrees = 0.0005
private let maximumCells = 20000
private let metersPerDegree = 111_320.0

enum SignalMapLevel {
    case good
    case weak
    case poor
}

struct SignalMapCell: Codable {
    var quality: Double
    var time: Double

    func level() -> SignalMapLevel {
        if quality >= 0.6 {
            .good
        } else if quality >= 0.25 {
            .weak
        } else {
            .poor
        }
    }
}

struct SignalMapSpot: Identifiable {
    let id: String
    let latitude: Double
    let longitude: Double
    let level: SignalMapLevel
}

struct SignalMap: Codable {
    private(set) var cells: [String: SignalMapCell] = [:]

    private static func longitudeDegrees(row: Int) -> Double {
        let latitude = (Double(row) * cellDegrees).rounded()
        return cellDegrees / max(cos(latitude * .pi / 180), 0.05)
    }

    private static func key(latitude: Double, longitude: Double) -> String {
        let row = Int((latitude / cellDegrees).rounded(.down))
        let column = Int((longitude / longitudeDegrees(row: row)).rounded(.down))
        return "\(row),\(column)"
    }

    mutating func add(latitude: Double, longitude: Double, quality: Double, time: Double) {
        let key = Self.key(latitude: latitude, longitude: longitude)
        if let cell = cells[key] {
            cells[key] = SignalMapCell(quality: 0.7 * cell.quality + 0.3 * quality, time: time)
        } else {
            cells[key] = SignalMapCell(quality: quality, time: time)
            if cells.count > maximumCells, let oldest = cells.min(by: { $0.value.time < $1.value.time }) {
                cells.removeValue(forKey: oldest.key)
            }
        }
    }

    func cell(latitude: Double, longitude: Double) -> SignalMapCell? {
        cells[Self.key(latitude: latitude, longitude: longitude)]
    }

    func isWeakAhead(latitude: Double, longitude: Double, course: Double) -> Bool {
        let angle = course * .pi / 180
        for meters in stride(from: 80.0, through: 240.0, by: 40.0) {
            let north = meters * cos(angle) / metersPerDegree
            let east = meters * sin(angle) / (metersPerDegree * max(cos(latitude * .pi / 180), 0.05))
            if let cell = cell(latitude: latitude + north, longitude: longitude + east),
               cell.level() == .poor
            {
                return true
            }
        }
        return false
    }

    func spots(maximum: Int) -> [SignalMapSpot] {
        cells.sorted { $0.value.time > $1.value.time }.prefix(maximum).compactMap { key, cell in
            let parts = key.split(separator: ",").compactMap { Int($0) }
            guard parts.count == 2 else {
                return nil
            }
            return SignalMapSpot(id: key,
                                 latitude: (Double(parts[0]) + 0.5) * cellDegrees,
                                 longitude: (Double(parts[1]) + 0.5) * Self.longitudeDegrees(row: parts[0]),
                                 level: cell.level())
        }
    }
}
