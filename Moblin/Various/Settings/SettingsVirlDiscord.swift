import Foundation

enum SettingsVirlDiscordNoise: String, Codable, CaseIterable {
    case off
    case standard
    case strong

    init(from decoder: any Decoder) throws {
        self = try Self(rawValue: decoder.singleValueContainer().decode(String.self)) ?? .strong
    }

    func toString() -> String {
        switch self {
        case .off:
            String(localized: "Off")
        case .standard:
            String(localized: "Standard")
        case .strong:
            String(localized: "Strong")
        }
    }
}

enum SettingsVirlDiscordOverlay: String, Codable, CaseIterable {
    case off
    case talking
    case everyone

    init(from decoder: any Decoder) throws {
        self = try Self(rawValue: decoder.singleValueContainer().decode(String.self)) ?? .everyone
    }

    func toString() -> String {
        switch self {
        case .off:
            String(localized: "Off")
        case .talking:
            String(localized: "Only who's talking")
        case .everyone:
            String(localized: "Everyone")
        }
    }
}

struct SettingsVirlDiscord: Codable, Equatable {
    var server: String = ""
    var channel: String = ""
    var viewersHear: Bool = false
    var volume: Float = 1
    var noise: SettingsVirlDiscordNoise = .strong
    var overlay: SettingsVirlDiscordOverlay = .everyone
    var joinSounds: Bool = true

    init() {}

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        server = container.decode(.server, String.self, "")
        channel = container.decode(.channel, String.self, "")
        viewersHear = container.decode(.viewersHear, Bool.self, false)
        volume = container.decode(.volume, Float.self, 1)
        noise = container.decode(.noise, SettingsVirlDiscordNoise.self, .strong)
        overlay = container.decode(.overlay, SettingsVirlDiscordOverlay.self, .everyone)
        joinSounds = container.decode(.joinSounds, Bool.self, true)
    }
}
