import Foundation

enum SettingsVirlGameMapZoom: String, Codable, CaseIterable {
    case close
    case normal
    case far

    init(from decoder: any Decoder) throws {
        self = try SettingsVirlGameMapZoom(
            rawValue: decoder.singleValueContainer().decode(String.self)
        ) ?? .normal
    }

    func toString() -> String {
        switch self {
        case .close:
            String(localized: "Close")
        case .normal:
            String(localized: "Normal")
        case .far:
            String(localized: "Far")
        }
    }

    func meters() -> Double {
        switch self {
        case .close:
            220
        case .normal:
            420
        case .far:
            900
        }
    }
}

enum SettingsVirlGameMapTravel: String, Codable, CaseIterable {
    case walking
    case cycling
    case driving

    init(from decoder: any Decoder) throws {
        self = try SettingsVirlGameMapTravel(
            rawValue: decoder.singleValueContainer().decode(String.self)
        ) ?? .walking
    }

    func toString() -> String {
        switch self {
        case .walking:
            String(localized: "Walk")
        case .cycling:
            String(localized: "Bike")
        case .driving:
            String(localized: "Drive")
        }
    }
}

struct SettingsVirlGameMapDestination: Codable, Equatable {
    var name: String
    var point: GameMapPoint
}

struct SettingsVirlGameMap: Codable, Equatable {
    var isOn = false
    var look: GameMapLook = .neon
    var corner: SettingsAlignment = .bottomLeft
    var size = 30.0
    var zoom: SettingsVirlGameMapZoom = .normal
    var turns = true
    var showLeft = true
    var delayMinutes = 0
    var travel: SettingsVirlGameMapTravel = .walking
    var destination: SettingsVirlGameMapDestination?
    var askedHome = false

    enum CodingKeys: CodingKey {
        case isOn
        case look
        case corner
        case size
        case zoom
        case turns
        case showLeft
        case delayMinutes
        case travel
        case destination
        case askedHome
    }

    init() {}

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isOn = container.decode(.isOn, Bool.self, false)
        look = container.decode(.look, GameMapLook.self, .neon)
        corner = container.decode(.corner, SettingsAlignment.self, .bottomLeft)
        size = container.decode(.size, Double.self, 30).clamped(to: 18 ... 50)
        zoom = container.decode(.zoom, SettingsVirlGameMapZoom.self, .normal)
        turns = container.decode(.turns, Bool.self, true)
        showLeft = container.decode(.showLeft, Bool.self, true)
        delayMinutes = container.decode(.delayMinutes, Int.self, 0).clamped(to: 0 ... 10)
        travel = container.decode(.travel, SettingsVirlGameMapTravel.self, .walking)
        destination = container.decode(.destination, SettingsVirlGameMapDestination?.self, nil)
        askedHome = container.decode(.askedHome, Bool.self, false)
    }
}
