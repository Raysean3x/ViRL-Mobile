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

private let virlLayoutVersion = 3

private let defaultVirlButtons: [SettingsQuickButtonType] = [
    .hideAll,
    .record,
    .snapshot,
    .widgets,
    .bitrate,
    .torch,
    .powerSaving,
    .lockScreen,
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
    @Published var smartQuality: Bool = true
    @Published var powerSavingAuto: Bool = false
    @Published var miniWindow: Bool = true
    @Published var batteryTime: Bool = false
    @Published var signalMapWarnings: Bool = true
    @Published var signalMap: Bool = false
    @Published var pipEnabled: Bool = false
    @Published var pipCorner: SettingsAlignment = .bottomRight
    @Published var pipSize: Double = 28
    var pipWidgetId: UUID?
    var lastBackCameraId: String = ""
    var lastFrontCameraId: String = ""
    var layoutVersion: Int = virlLayoutVersion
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
        case smartQuality
        case powerSavingAuto
        case miniWindow
        case batteryTime
        case signalMapWarnings
        case signalMap
        case pipEnabled
        case pipCorner
        case pipSize
        case pipWidgetId
        case lastBackCameraId
        case lastFrontCameraId
        case layoutVersion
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
        try container.encode(.smartQuality, smartQuality)
        try container.encode(.powerSavingAuto, powerSavingAuto)
        try container.encode(.miniWindow, miniWindow)
        try container.encode(.batteryTime, batteryTime)
        try container.encode(.signalMapWarnings, signalMapWarnings)
        try container.encode(.signalMap, signalMap)
        try container.encode(.pipEnabled, pipEnabled)
        try container.encode(.pipCorner, pipCorner)
        try container.encode(.pipSize, pipSize)
        try container.encode(.pipWidgetId, pipWidgetId)
        try container.encode(.lastBackCameraId, lastBackCameraId)
        try container.encode(.lastFrontCameraId, lastFrontCameraId)
        try container.encode(.layoutVersion, layoutVersion)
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
        smartQuality = container.decode(.smartQuality, Bool.self, true)
        powerSavingAuto = container.decode(.powerSavingAuto, Bool.self, false)
        miniWindow = container.decode(.miniWindow, Bool.self, true)
        batteryTime = container.decode(.batteryTime, Bool.self, false)
        signalMapWarnings = container.decode(.signalMapWarnings, Bool.self, true)
        signalMap = container.decode(.signalMap, Bool.self, false)
        pipEnabled = container.decode(.pipEnabled, Bool.self, false)
        pipCorner = container.decode(.pipCorner, SettingsAlignment.self, .bottomRight)
        pipSize = container.decode(.pipSize, Double.self, 28)
        pipWidgetId = container.decode(.pipWidgetId, UUID?.self, nil)
        lastBackCameraId = container.decode(.lastBackCameraId, String.self, "")
        lastFrontCameraId = container.decode(.lastFrontCameraId, String.self, "")
        layoutVersion = container.decode(.layoutVersion, Int.self, 1)
        install = container.decode(.install, String.self, UUID().uuidString)
        streamId = container.decode(.streamId, UUID?.self, nil)
        homeUrl = container.decode(.homeUrl, String.self, "")
        awayUrl = container.decode(.awayUrl, String.self, "")
        homePage = container.decode(.homePage, String.self, "")
        awayPage = container.decode(.awayPage, String.self, "")
    }

    func migrate() -> Bool {
        guard layoutVersion < virlLayoutVersion else {
            return false
        }
        layoutVersion = virlLayoutVersion
        buttons = defaultVirlButtons + buttons.filter {
            !defaultVirlButtons.contains($0) && ![.toolkit, .mute, .chat].contains($0)
        }
        return true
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
