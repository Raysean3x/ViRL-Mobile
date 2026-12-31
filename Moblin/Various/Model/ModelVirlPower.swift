import AVKit
import SwiftUI

private let powerSavingBrightness = 0.1
private let powerSavingBatteryLevel = 0.2
private let signalChangeSeconds = 5
private let fullSignalBitrate: Int64 = 4_000_000
private let weakSignalBitrate: Int64 = 900_000
private let poorSignalBitrate: Int64 = 400_000

let weakSignalMessage = String(localized: "Weak signal")

enum VirlSignal {
    case good
    case weak
    case poor
}

enum VirlTab: CaseIterable {
    case controls
    case chat
    case toolkit
    case settings
}

@MainActor
class VirlState: ObservableObject {
    @Published var previewPaused = false
    @Published var powerSaving = false
    @Published var hidden = false
    @Published var batteryTimeLeft: String?
    let privacyEffect = PrivacyEffect()
    var mutedBeforeHidden = false
    var batteryTime = BatteryTimeEstimator()
    let startTime = ContinuousClock.now
    @Published var signal: VirlSignal = .good
    @Published var signalQuality = 1.0
    @Published var voiceFirst = false
    @Published var connection: StreamState = .disconnected
    @Published var accounts: [VirlAccount] = []
    var speakerForced = false
    var pendingSignal: VirlSignal = .good
    var pendingSignalCount = 0
    var savedBrightness: CGFloat?
    var powerSavingSuggested = false
    var stoppedInBackground = false
    var followsAfterBackground = false
    var discordAfterBackground = false
    var leftCallInBackground = false
    var pausedBeforeSaving = false
    var hot = false
    var dimmedByHeat = false
    let coolTimer = MainTimer()

    func account(platform: Platform) -> VirlAccount? {
        accounts.first { $0.platform == platform }
    }
}

extension Model {
    private func migrateVirlStream() {
        guard database.virl.streamVersion < virlStreamVersion else {
            return
        }
        database.virl.streamVersion = virlStreamVersion
        guard let stream = database.streams.first(where: { $0.id == database.virl.streamId }) else {
            return
        }
        stream.codec = .h265hevc
        if stream.bitrate == 6_000_000 {
            stream.bitrate = VirlDataUse.balanced.bitrate()
        }
    }

    func setSmallVideo(on: Bool) {
        guard !isLive else {
            return
        }
        stream.codec = on ? .h265hevc : .h264avc
        reloadStreamIfEnabled(stream: stream)
        storeSettings()
    }

    func setDataUse(bitrate: UInt32) {
        setBitrate(bitrate: bitrate)
        storeSettings()
    }

    private func migrateVirlMic() {
        guard database.virl.micVersion < virlMicVersion else {
            return
        }
        database.virl.micVersion = virlMicVersion
        database.debug.bluetoothOutputOnly = false
    }

    func migrateVirlSettings() {
        applyVirlTheme()
        migrateVirlStream()
        migrateVirlMic()
        migrateVirlSmoothWalking()
        migrateVirlTurning()
        guard database.virl.migrate() else {
            return
        }
        for stream in database.streams {
            stream.backgroundStreaming = true
            stream.backgroundStreamingPiP = true
        }
        database.virl.readChat = database.chat.textToSpeechEnabled
        database.chat.textToSpeechBluetoothSpeakerOnly = true
    }

    func currentVirlTab() -> VirlTab {
        switch showingPanel {
        case .none:
            .controls
        case .chat:
            .chat
        case .toolkit:
            .toolkit
        case .settings:
            .settings
        default:
            .controls
        }
    }

    func selectVirlTab(tab: VirlTab) {
        let type: SettingsQuickButtonType?
        let panel: ShowingPanel
        switch tab {
        case .controls:
            type = nil
            panel = .none
        case .chat:
            type = .chat
            panel = .chat
        case .toolkit:
            type = .toolkit
            panel = .toolkit
        case .settings:
            type = nil
            panel = .settings
        }
        guard showingPanel != panel else {
            return
        }
        toggleShowingPanel(type: type, panel: panel)
        updateLutsButtonState()
        updateAutoSceneSwitcherButtonState()
    }

    func setPreviewPaused(on: Bool) {
        virlState.previewPaused = on
        if on {
            disableScreenPreview()
        } else {
            maybeEnableScreenPreview()
        }
    }

    func setPowerSaving(on: Bool, quiet: Bool = false) {
        guard on != virlState.powerSaving else {
            return
        }
        virlState.powerSaving = on
        setQuickButton(type: .powerSaving, isOn: on)
        if on {
            virlState.pausedBeforeSaving = virlState.previewPaused
            setPreviewPaused(on: true)
        } else if !virlState.pausedBeforeSaving {
            setPreviewPaused(on: false)
        }
        if on {
            dimScreen()
        } else {
            restoreScreenBrightness()
            virlState.dimmedByHeat = false
        }
        guard !quiet else {
            return
        }
        if on {
            makeToast(title: String(localized: "Power saving on"),
                      subTitle: String(localized: "Your stream keeps running."))
        } else {
            makeToast(title: String(localized: "Power saving off"))
        }
    }

    func setHideAll(on: Bool) {
        guard on != virlState.hidden else {
            return
        }
        virlState.hidden = on
        if on {
            virlState.mutedBeforeHidden = audio.muted
            setMuted(value: true)
        } else {
            setMuted(value: virlState.mutedBeforeHidden)
        }
        setQuickButton(type: .mute, isOn: audio.muted)
        setFilterQuickButton(type: .hideAll, on: on)
        UINotificationFeedbackGenerator().notificationOccurred(on ? .warning : .success)
    }

    func updateBatteryTimeLeft() {
        let seconds = virlState.startTime.duration(to: .now).seconds
        if isBatteryCharging() {
            virlState.batteryTime.reset()
        } else {
            virlState.batteryTime.update(level: battery.level, seconds: seconds)
        }
        var text: String?
        if database.virl.batteryTime, let left = virlState.batteryTime.secondsLeft(seconds: seconds) {
            let minutes = Int(left / 60)
            text = minutes >= 60
                ? String(localized: "\(minutes / 60)h \(minutes % 60)m")
                : String(localized: "\(minutes)m")
        }
        if virlState.batteryTimeLeft != text {
            virlState.batteryTimeLeft = text
        }
    }

    private func dimScreen() {
        guard !isMac(), virlState.savedBrightness == nil else {
            return
        }
        let brightness = UIScreen.main.brightness
        guard brightness > powerSavingBrightness else {
            return
        }
        virlState.savedBrightness = brightness
        UIScreen.main.brightness = powerSavingBrightness
    }

    private func restoreScreenBrightness() {
        guard let savedBrightness = virlState.savedBrightness else {
            return
        }
        virlState.savedBrightness = nil
        UIScreen.main.brightness = savedBrightness
    }

    func updatePowerSavingFromBattery() {
        guard !isBatteryCharging() else {
            virlState.powerSavingSuggested = false
            return
        }
        guard database.virl.powerSavingAuto, !virlState.powerSavingSuggested, !virlState.powerSaving,
              isAppActive, battery.level >= 0, battery.level <= powerSavingBatteryLevel
        else {
            return
        }
        virlState.powerSavingSuggested = true
        setPowerSaving(on: true)
    }

    func virlActiveChanged() {
        if isAppActive {
            makeClips()
            closePictureInPictureIfActive()
            if virlState.powerSaving {
                dimScreen()
            }
            if virlState.previewPaused {
                disableScreenPreview()
            }
        } else {
            restoreScreenBrightness()
            if virlState.previewPaused, pictureInPictureEnabled() {
                maybeEnableScreenPreview()
            }
        }
    }

    func updateVirlSignal(speed: Int64) {
        let target = Int64(stream.bitrate)
        let quality = Double(speed) / Double(max(min(target, fullSignalBitrate), 1))
        let roundedQuality = (min(max(quality, 0), 1) * 20).rounded() / 20
        if virlState.signalQuality != roundedQuality {
            virlState.signalQuality = roundedQuality
        }
        let signal: VirlSignal = if speed < min(poorSignalBitrate, target / 3) {
            .poor
        } else if speed < min(weakSignalBitrate, target / 2) {
            .weak
        } else {
            .good
        }
        guard signal != virlState.signal else {
            virlState.pendingSignalCount = 0
            return
        }
        if signal != virlState.pendingSignal {
            virlState.pendingSignal = signal
            virlState.pendingSignalCount = 0
        }
        virlState.pendingSignalCount += 1
        guard virlState.pendingSignalCount >= signalChangeSeconds else {
            return
        }
        virlState.pendingSignalCount = 0
        let wasGood = virlState.signal == .good
        virlState.signal = signal
        guard database.lowBitrateWarning, streamState == .connected else {
            return
        }
        if signal == .good {
            makeToast(title: String(localized: "Signal is back"))
        } else if wasGood {
            makeWarningToast(title: weakSignalMessage,
                             subTitle: String(localized: "Quality is lowered to keep you live."),
                             vibrate: true)
        }
    }

    func voiceFirstChanged(on: Bool) {
        guard virlState.voiceFirst != on else {
            return
        }
        virlState.voiceFirst = on
        recordRecapVoiceFirst(on: on)
        guard streamState == .connected else {
            return
        }
        if on {
            makeWarningToast(title: String(localized: "Voice first"),
                             subTitle: String(localized: "Viewers see your last picture and still hear you."),
                             vibrate: true)
        } else {
            makeToast(title: String(localized: "Your video is back"))
        }
    }

    func resetVirlSignal() {
        virlState.pendingSignalCount = 0
        virlState.signal = .good
    }

    func setSmartQuality(on: Bool) {
        database.virl.smartQuality = on
        for stream in database.streams {
            stream.srt.adaptiveBitrateEnabled = on
            stream.rtmp.adaptiveBitrateEnabled = on
            stream.rist.adaptiveBitrateEnabled = on
        }
        if !isLive {
            reloadStream()
            sceneUpdated(attachCamera: true, updateRemoteScene: false)
        }
        storeSettings()
    }

    func isMiniWindowWanted() -> Bool {
        if isLive || isRecording {
            stream.backgroundStreaming && stream.backgroundStreamingPiP
        } else {
            database.virl.miniWindow && !isChatPhone()
        }
    }

    func isIdleMiniWindow() -> Bool {
        !isLive && !isRecording && isMiniWindowWanted() && pictureInPictureEnabled()
    }

    func stopIdleMiniWindowIfClosed() {
        guard UIApplication.shared.applicationState == .background, !inServiceBackground,
              pipController?.isPictureInPictureActive != true,
              !isLive, !isRecording, database.virl.miniWindow, !virlState.stoppedInBackground
        else {
            return
        }
        virlState.stoppedInBackground = true
        stopForBackground()
    }
}
