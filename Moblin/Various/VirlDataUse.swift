import Foundation

enum VirlDataUse: CaseIterable {
    case saver
    case balanced
    case best

    func bitrate() -> UInt32 {
        switch self {
        case .saver:
            3_000_000
        case .balanced:
            5_000_000
        case .best:
            8_000_000
        }
    }

    func toString() -> String {
        switch self {
        case .saver:
            String(localized: "Save data")
        case .balanced:
            String(localized: "Balanced")
        case .best:
            String(localized: "Best picture")
        }
    }

    static func gigabytesPerHour(videoBitrate: UInt32, audioBitrate: UInt32) -> Double {
        Double(videoBitrate + audioBitrate) * 1.05 * 3600 / 8 / 1_000_000_000
    }
}
