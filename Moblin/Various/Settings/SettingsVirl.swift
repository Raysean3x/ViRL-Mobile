import Foundation
import SwiftUI

enum SettingsVirlButtonSize: String, Codable, CaseIterable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"

    init(from decoder: any Decoder) throws {
        self = try SettingsVirlButtonSize(rawValue: decoder.singleValueContainer().decode(String.self)) ??
            .medium
    }

    func toString() -> String {
        switch self {
        case .small:
            String(localized: "Small")
        case .medium:
            String(localized: "Medium")
        case .large:
            String(localized: "Large")
        }
    }

    func height() -> Double {
        switch self {
        case .small:
            44
        case .medium:
            54
        case .large:
            68
        }
    }
}

private let defaultVirlButtons: [SettingsQuickButtonType] = [
    .toolkit,
    .mute,
    .chat,
    .widgets,
    .record,
    .snapshot,
    .bitrate,
    .torch,
    .blackScreen,
]

class SettingsVirl: Codable, ObservableObject {
    @Published var buttons: [SettingsQuickButtonType] = defaultVirlButtons
    @Published var buttonSize: SettingsVirlButtonSize = .medium
    @Published var columns: Int = 3
    @Published var openingAnimation: Bool = true
    @Published var externalCameraAutoSwitch: Bool = true
    var externalCameraId: UUID?
    @Published var pcName: String = ""
    @Published var deviceName: String = ""
    var install: String = UUID().uuidString
    var streamId: UUID?
    var homeUrl: String = ""
    var awayUrl: String = ""
    var homePage: String = ""
    var awayPage: String = ""

    enum CodingKeys: CodingKey {
        case buttons
        case buttonSize
        case columns
        case openingAnimation
        case externalCameraAutoSwitch
        case externalCameraId
        case pcName
        case deviceName
        case install
        case streamId
        case homeUrl
        case awayUrl
        case homePage
        case awayPage
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(.buttons, buttons)
        try container.encode(.buttonSize, buttonSize)
        try container.encode(.columns, columns)
        try container.encode(.openingAnimation, openingAnimation)
        try container.encode(.externalCameraAutoSwitch, externalCameraAutoSwitch)
        try container.encode(.externalCameraId, externalCameraId)
        try container.encode(.pcName, pcName)
        try container.encode(.deviceName, deviceName)
        try container.encode(.install, install)
        try container.encode(.streamId, streamId)
        try container.encode(.homeUrl, homeUrl)
        try container.encode(.awayUrl, awayUrl)
        try container.encode(.homePage, homePage)
        try container.encode(.awayPage, awayPage)
    }

    init() {}

    required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        buttons = container.decode(.buttons, [SettingsQuickButtonType].self, defaultVirlButtons)
            .filter { $0 != .unknown }
        buttonSize = container.decode(.buttonSize, SettingsVirlButtonSize.self, .medium)
        columns = container.decode(.columns, Int.self, 3).clamped(to: 2 ... 5)
        openingAnimation = container.decode(.openingAnimation, Bool.self, true)
        externalCameraAutoSwitch = container.decode(.externalCameraAutoSwitch, Bool.self, true)
        externalCameraId = container.decode(.externalCameraId, UUID?.self, nil)
        pcName = container.decode(.pcName, String.self, "")
        deviceName = container.decode(.deviceName, String.self, "")
        install = container.decode(.install, String.self, UUID().uuidString)
        streamId = container.decode(.streamId, UUID?.self, nil)
        homeUrl = container.decode(.homeUrl, String.self, "")
        awayUrl = container.decode(.awayUrl, String.self, "")
        homePage = container.decode(.homePage, String.self, "")
        awayPage = container.decode(.awayPage, String.self, "")
    }

    func isPaired() -> Bool {
        !pcName.isEmpty
    }

    func resetButtons() {
        buttons = defaultVirlButtons
        buttonSize = .medium
        columns = 3
    }
}
