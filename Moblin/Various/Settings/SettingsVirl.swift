import Foundation
import SwiftUI

private let firstPcKey = "toolkit"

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

enum SettingsVirlSpeechOutput: String, Codable, CaseIterable {
    case automatic
    case headphones
    case speaker

    init(from decoder: any Decoder) throws {
        self = try SettingsVirlSpeechOutput(
            rawValue: decoder.singleValueContainer().decode(String.self)
        ) ?? .headphones
    }

    func toString() -> String {
        switch self {
        case .automatic:
            String(localized: "Automatic")
        case .headphones:
            String(localized: "AirPods or headphones")
        case .speaker:
            String(localized: "iPhone speaker")
        }
    }
}

enum SettingsVirlActivity: String, Codable, CaseIterable {
    case follow
    case subscription
    case gift
    case bits
    case raid
    case reward
    case other

    init(from decoder: any Decoder) throws {
        self = try SettingsVirlActivity(rawValue: decoder.singleValueContainer().decode(String.self)) ??
            .other
    }

    func toString() -> String {
        switch self {
        case .follow:
            String(localized: "Follows")
        case .subscription:
            String(localized: "Subscriptions and memberships")
        case .gift:
            String(localized: "Gifted subscriptions")
        case .bits:
            String(localized: "Bits, Kicks and Super Chats")
        case .raid:
            String(localized: "Raids and hosts")
        case .reward:
            String(localized: "Channel point rewards")
        case .other:
            String(localized: "Watch streaks and hype trains")
        }
    }

    func image() -> String {
        switch self {
        case .follow:
            "heart.fill"
        case .subscription:
            "star.fill"
        case .gift:
            "gift.fill"
        case .bits:
            "diamond.fill"
        case .raid:
            "person.3.fill"
        case .reward:
            "medal.fill"
        case .other:
            "flame.fill"
        }
    }
}

enum SettingsVirlGimbalAction: String, Codable, CaseIterable {
    case nothing
    case flipCamera
    case marker
    case record
    case snapshot
    case mute
    case hideAll
    case nextScene
    case torch
    case instantReplay

    init(from decoder: any Decoder) throws {
        self = try SettingsVirlGimbalAction(
            rawValue: decoder.singleValueContainer().decode(String.self)
        ) ?? .nothing
    }

    func toString() -> String {
        switch self {
        case .nothing:
            String(localized: "Nothing")
        case .flipCamera:
            String(localized: "Flip the camera")
        case .marker:
            String(localized: "Mark the moment on Twitch")
        case .record:
            String(localized: "Start or stop recording")
        case .snapshot:
            String(localized: "Take a photo")
        case .mute:
            String(localized: "Mute or unmute")
        case .hideAll:
            String(localized: "Privacy on or off")
        case .nextScene:
            String(localized: "Next scene")
        case .torch:
            String(localized: "Light on or off")
        case .instantReplay:
            String(localized: "Instant replay")
        }
    }
}

enum SettingsVirlChatColors: String, Codable, CaseIterable {
    case different
    case site
    case off

    init(from decoder: any Decoder) throws {
        self = try SettingsVirlChatColors(rawValue: decoder.singleValueContainer().decode(String.self)) ??
            .different
    }

    func toString() -> String {
        switch self {
        case .different:
            String(localized: "Different colors")
        case .site:
            String(localized: "Shades by site")
        case .off:
            String(localized: "Off")
        }
    }
}

enum SettingsVirlClipShape: String, Codable, CaseIterable {
    case tall
    case stream

    init(from decoder: any Decoder) throws {
        self = try SettingsVirlClipShape(rawValue: decoder.singleValueContainer().decode(String.self)) ??
            .tall
    }

    func toString() -> String {
        switch self {
        case .tall:
            String(localized: "Tall")
        case .stream:
            String(localized: "Same as the stream")
        }
    }
}

struct SettingsVirlPc: Codable, Equatable, Identifiable {
    var key: String
    var name: String
    var deviceName: String = ""
    var homeUrl: String = ""
    var awayUrl: String = ""
    var homePage: String = ""
    var awayPage: String = ""
    var link: String = ""

    var id: String {
        key
    }
}

private let virlLayoutVersion = 5
let virlStreamVersion = 1
let virlMicVersion = 1
let virlSmoothVersion = 1

private let defaultVirlButtons: [SettingsQuickButtonType] = [
    .ingests,
    .obs,
    .followMe,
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
    @Published var videoStatus: Bool = false
    @Published var mutedActivities: [SettingsVirlActivity] = []
    @Published var readActivity: Bool = false
    @Published var readChat: Bool = false
    @Published var speechOutput: SettingsVirlSpeechOutput = .headphones
    @Published var batteryTime: Bool = false
    @Published var heatProtection: Bool = true
    @Published var signalMapWarnings: Bool = true
    @Published var signalMap: Bool = false
    @Published var pipEnabled: Bool = false
    @Published var pipCorner: SettingsAlignment = .bottomRight
    @Published var pipSize: Double = 28
    var pipWidgetId: UUID?
    @Published var followSpeed: FollowSpeed = .medium
    @Published var followTrigger: Bool = true
    @Published var followFindAgain: Bool = true
    @Published var followKeepSize: Bool = false
    @Published var handSigns: Bool = true
    @Published var nightMode: Bool = true
    @Published var steadyColors: Bool = false
    @Published var steadyBrightness: Bool = false
    @Published var loudPlaceHelper: Bool = false
    var skippedMics: [String] = []
    @Published var voiceFirst: Bool = true
    @Published var gameMap: SettingsVirlGameMap = .init()
    @Published var discord: SettingsVirlDiscord = .init()
    var plusHours: VirlPlusHours = .init()
    @Published var gimbalAction: SettingsVirlGimbalAction = .flipCamera
    @Published var chatColors: SettingsVirlChatColors = .different
    @Published var chatMentions: Bool = true
    @Published var chatQuestions: Bool = true
    var followSteerings: [String: FollowSteering] = [:]
    var followGimbalId: UUID?
    var lastBackCameraId: String = ""
    var lastFrontCameraId: String = ""
    var layoutVersion: Int = virlLayoutVersion
    var install: String = UUID().uuidString
    var streamId: UUID?
    var homeUrl: String = ""
    var awayUrl: String = ""
    var homePage: String = ""
    var awayPage: String = ""
    var pcKey: String = firstPcKey
    var pcLink: String = ""
    @Published var otherPcs: [SettingsVirlPc] = []
    @Published var fixedPc: Bool = false
    var streamVersion: Int = virlStreamVersion
    var micVersion: Int = virlMicVersion
    @Published var theme: SettingsVirlTheme = .virl
    @Published var evenVoice: Bool = true
    @Published var fullscreenChat: Bool = false
    @Published var fullscreenActivity: Bool = false
    @Published var activityPopups: Bool = true
    @Published var edgeGlow: Bool = true
    var phoneStreamId: UUID?
    @Published var phoneName: String = ""
    @Published var supportSounds: Bool = true
    @Published var supportSoundVolume: Float = 0.5
    @Published var clips: Bool = false
    @Published var clipShape: SettingsVirlClipShape = .tall
    @Published var clipsToPhotos: Bool = true
    @Published var recapViewers: Bool = true
    var raidFriends: [String] = []
    @Published var blurOnCalls: Bool = false
    @Published var smoothWalking: Bool = true
    var smoothVersion: Int = virlSmoothVersion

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
        case videoStatus
        case mutedActivities
        case readActivity
        case readChat
        case speechOutput
        case batteryTime
        case heatProtection
        case signalMapWarnings
        case signalMap
        case pipEnabled
        case pipCorner
        case pipSize
        case pipWidgetId
        case followSpeed
        case followTrigger
        case followFindAgain
        case followKeepSize
        case handSigns
        case nightMode
        case steadyColors
        case steadyBrightness
        case loudPlaceHelper
        case skippedMics
        case voiceFirst
        case gameMap
        case discord
        case plusHours
        case gimbalAction
        case chatColors
        case chatMentions
        case chatQuestions
        case followSteerings
        case followGimbalId
        case lastBackCameraId
        case lastFrontCameraId
        case layoutVersion
        case install
        case streamId
        case homeUrl
        case awayUrl
        case homePage
        case awayPage
        case pcKey
        case pcLink
        case otherPcs
        case fixedPc
        case streamVersion
        case micVersion
        case theme
        case evenVoice
        case fullscreenChat
        case fullscreenActivity
        case activityPopups
        case edgeGlow
        case phoneStreamId
        case phoneName
        case supportSounds
        case supportSoundVolume
        case clips
        case clipShape
        case clipsToPhotos
        case recapViewers
        case raidFriends
        case blurOnCalls
        case smoothWalking
        case smoothVersion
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
        try container.encode(.videoStatus, videoStatus)
        try container.encode(.mutedActivities, mutedActivities)
        try container.encode(.readActivity, readActivity)
        try container.encode(.readChat, readChat)
        try container.encode(.speechOutput, speechOutput)
        try container.encode(.batteryTime, batteryTime)
        try container.encode(.heatProtection, heatProtection)
        try container.encode(.signalMapWarnings, signalMapWarnings)
        try container.encode(.signalMap, signalMap)
        try container.encode(.pipEnabled, pipEnabled)
        try container.encode(.pipCorner, pipCorner)
        try container.encode(.pipSize, pipSize)
        try container.encode(.pipWidgetId, pipWidgetId)
        try container.encode(.followSpeed, followSpeed)
        try container.encode(.followTrigger, followTrigger)
        try container.encode(.followFindAgain, followFindAgain)
        try container.encode(.followKeepSize, followKeepSize)
        try container.encode(.handSigns, handSigns)
        try container.encode(.nightMode, nightMode)
        try container.encode(.steadyColors, steadyColors)
        try container.encode(.steadyBrightness, steadyBrightness)
        try container.encode(.loudPlaceHelper, loudPlaceHelper)
        try container.encode(.skippedMics, skippedMics)
        try container.encode(.voiceFirst, voiceFirst)
        try container.encode(.gameMap, gameMap)
        try container.encode(.discord, discord)
        try container.encode(.plusHours, plusHours)
        try container.encode(.gimbalAction, gimbalAction)
        try container.encode(.chatColors, chatColors)
        try container.encode(.chatMentions, chatMentions)
        try container.encode(.chatQuestions, chatQuestions)
        try container.encode(.followSteerings, followSteerings)
        try container.encode(.followGimbalId, followGimbalId)
        try container.encode(.lastBackCameraId, lastBackCameraId)
        try container.encode(.lastFrontCameraId, lastFrontCameraId)
        try container.encode(.layoutVersion, layoutVersion)
        try container.encode(.install, install)
        try container.encode(.streamId, streamId)
        try container.encode(.homeUrl, homeUrl)
        try container.encode(.awayUrl, awayUrl)
        try container.encode(.homePage, homePage)
        try container.encode(.awayPage, awayPage)
        try container.encode(.pcKey, pcKey)
        try container.encode(.pcLink, pcLink)
        try container.encode(.otherPcs, otherPcs)
        try container.encode(.fixedPc, fixedPc)
        try container.encode(.streamVersion, streamVersion)
        try container.encode(.micVersion, micVersion)
        try container.encode(.theme, theme)
        try container.encode(.evenVoice, evenVoice)
        try container.encode(.fullscreenChat, fullscreenChat)
        try container.encode(.fullscreenActivity, fullscreenActivity)
        try container.encode(.activityPopups, activityPopups)
        try container.encode(.edgeGlow, edgeGlow)
        try container.encode(.phoneStreamId, phoneStreamId)
        try container.encode(.phoneName, phoneName)
        try container.encode(.supportSounds, supportSounds)
        try container.encode(.supportSoundVolume, supportSoundVolume)
        try container.encode(.clips, clips)
        try container.encode(.clipShape, clipShape)
        try container.encode(.clipsToPhotos, clipsToPhotos)
        try container.encode(.recapViewers, recapViewers)
        try container.encode(.raidFriends, raidFriends)
        try container.encode(.blurOnCalls, blurOnCalls)
        try container.encode(.smoothWalking, smoothWalking)
        try container.encode(.smoothVersion, smoothVersion)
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
        videoStatus = container.decode(.videoStatus, Bool.self, false)
        mutedActivities = container.decode(.mutedActivities, [SettingsVirlActivity].self, [])
        readActivity = container.decode(.readActivity, Bool.self, false)
        readChat = container.decode(.readChat, Bool.self, false)
        speechOutput = container.decode(.speechOutput, SettingsVirlSpeechOutput.self, .headphones)
        heatProtection = container.decode(.heatProtection, Bool.self, true)
        batteryTime = container.decode(.batteryTime, Bool.self, false)
        signalMapWarnings = container.decode(.signalMapWarnings, Bool.self, true)
        signalMap = container.decode(.signalMap, Bool.self, false)
        pipEnabled = container.decode(.pipEnabled, Bool.self, false)
        pipCorner = container.decode(.pipCorner, SettingsAlignment.self, .bottomRight)
        pipSize = container.decode(.pipSize, Double.self, 28)
        pipWidgetId = container.decode(.pipWidgetId, UUID?.self, nil)
        followSpeed = container.decode(.followSpeed, FollowSpeed.self, .medium)
        followTrigger = container.decode(.followTrigger, Bool.self, true)
        followFindAgain = container.decode(.followFindAgain, Bool.self, true)
        followKeepSize = container.decode(.followKeepSize, Bool.self, false)
        handSigns = container.decode(.handSigns, Bool.self, true)
        nightMode = container.decode(.nightMode, Bool.self, true)
        steadyColors = container.decode(.steadyColors, Bool.self, false)
        steadyBrightness = container.decode(.steadyBrightness, Bool.self, false)
        loudPlaceHelper = container.decode(.loudPlaceHelper, Bool.self, false)
        skippedMics = container.decode(.skippedMics, [String].self, [])
        voiceFirst = container.decode(.voiceFirst, Bool.self, true)
        gameMap = container.decode(.gameMap, SettingsVirlGameMap.self, .init())
        discord = container.decode(.discord, SettingsVirlDiscord.self, .init())
        plusHours = container.decode(.plusHours, VirlPlusHours.self, .init())
        gimbalAction = container.decode(.gimbalAction, SettingsVirlGimbalAction.self, .flipCamera)
        chatColors = container.decode(.chatColors, SettingsVirlChatColors.self, .different)
        chatMentions = container.decode(.chatMentions, Bool.self, true)
        chatQuestions = container.decode(.chatQuestions, Bool.self, true)
        followSteerings = container.decode(.followSteerings, [String: FollowSteering].self, [:])
        followGimbalId = container.decode(.followGimbalId, UUID?.self, nil)
        lastBackCameraId = container.decode(.lastBackCameraId, String.self, "")
        lastFrontCameraId = container.decode(.lastFrontCameraId, String.self, "")
        layoutVersion = container.decode(.layoutVersion, Int.self, 1)
        install = container.decode(.install, String.self, UUID().uuidString)
        streamId = container.decode(.streamId, UUID?.self, nil)
        homeUrl = container.decode(.homeUrl, String.self, "")
        awayUrl = container.decode(.awayUrl, String.self, "")
        homePage = container.decode(.homePage, String.self, "")
        awayPage = container.decode(.awayPage, String.self, "")
        pcKey = container.decode(.pcKey, String.self, firstPcKey)
        pcLink = container.decode(.pcLink, String.self, awayPage)
        otherPcs = container.decode(.otherPcs, [SettingsVirlPc].self, [])
        fixedPc = container.decode(.fixedPc, Bool.self, false)
        streamVersion = container.decode(.streamVersion, Int.self, 0)
        micVersion = container.decode(.micVersion, Int.self, 0)
        theme = container.decode(.theme, SettingsVirlTheme.self, .virl)
        evenVoice = container.decode(.evenVoice, Bool.self, true)
        fullscreenChat = container.decode(.fullscreenChat, Bool.self, false)
        fullscreenActivity = container.decode(.fullscreenActivity, Bool.self, false)
        activityPopups = container.decode(.activityPopups, Bool.self, true)
        edgeGlow = container.decode(.edgeGlow, Bool.self, true)
        phoneStreamId = container.decode(.phoneStreamId, UUID?.self, nil)
        phoneName = container.decode(.phoneName, String.self, "")
        supportSounds = container.decode(.supportSounds, Bool.self, true)
        supportSoundVolume = container.decode(.supportSoundVolume, Float.self, 0.5)
        clips = container.decode(.clips, Bool.self, false)
        clipShape = container.decode(.clipShape, SettingsVirlClipShape.self, .tall)
        clipsToPhotos = container.decode(.clipsToPhotos, Bool.self, true)
        recapViewers = container.decode(.recapViewers, Bool.self, true)
        raidFriends = container.decode(.raidFriends, [String].self, [])
        blurOnCalls = container.decode(.blurOnCalls, Bool.self, false)
        smoothWalking = container.decode(.smoothWalking, Bool.self, true)
        smoothVersion = container.decode(.smoothVersion, Int.self, 0)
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

    func currentPc() -> SettingsVirlPc {
        SettingsVirlPc(key: pcKey,
                       name: pcName,
                       deviceName: deviceName,
                       homeUrl: homeUrl,
                       awayUrl: awayUrl,
                       homePage: homePage,
                       awayPage: awayPage,
                       link: pcLink)
    }

    func allPcs() -> [SettingsVirlPc] {
        ([currentPc()] + otherPcs).sorted { $0.key == firstPcKey && $1.key != firstPcKey }
    }

    func usePc(pc: SettingsVirlPc) {
        guard pc.key != pcKey else {
            return
        }
        otherPcs = otherPcs.filter { $0.key != pc.key } + [currentPc()]
        setCurrentPc(pc: pc)
    }

    func setCurrentPc(pc: SettingsVirlPc) {
        pcKey = pc.key
        deviceName = pc.deviceName
        homeUrl = pc.homeUrl
        awayUrl = pc.awayUrl
        homePage = pc.homePage
        awayPage = pc.awayPage
        pcLink = pc.link
        pcName = pc.name
    }

    func resetButtons() {
        buttons = defaultVirlButtons
        buttonSize = .medium
        columns = 3
    }
}
