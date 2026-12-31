import Foundation

enum SettingsVirlTheme: String, Codable, CaseIterable {
    case virl
    case midnight
    case ocean
    case teal
    case sunset
    case pink

    init(from decoder: any Decoder) throws {
        self = try SettingsVirlTheme(rawValue: decoder.singleValueContainer().decode(String.self)) ?? .virl
    }

    func toString() -> String {
        switch self {
        case .virl:
            String(localized: "ViRL")
        case .midnight:
            String(localized: "Midnight")
        case .ocean:
            String(localized: "Ocean")
        case .teal:
            String(localized: "Teal")
        case .sunset:
            String(localized: "Sunset")
        case .pink:
            String(localized: "Pink")
        }
    }
}

enum VirlAppIcon: String, CaseIterable {
    case phone
    case virl
    case midnight
    case ocean
    case teal
    case sunset
    case pink

    init(alternateName: String?) {
        self = VirlAppIcon.allCases.first { $0.alternateName() == alternateName } ?? .phone
    }

    func alternateName() -> String? {
        self == .phone ? nil : "AppIcon-\(rawValue)"
    }

    func previewName() -> String {
        "IconPreview-\(rawValue)"
    }

    func toString() -> String {
        if let theme = SettingsVirlTheme(rawValue: rawValue) {
            theme.toString()
        } else {
            String(localized: "Phone")
        }
    }
}
