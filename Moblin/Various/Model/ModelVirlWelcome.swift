import AVFoundation
import SwiftUI

private let welcomeDoneKey = "virlWelcomeDone"
private let twitchIngestUrl = "rtmp://live.twitch.tv/app"

enum VirlWelcomeStep {
    case hello
    case name
    case choose
    case permissions
    case signIn
    case scan
    case ready
    case leaving
}

enum VirlWelcomeMode {
    case whole
    case newName
    case changeName
}

enum VirlWelcomeButton: Equatable {
    case normal
    case blank
    case lit(since: Date)
}

@MainActor
class VirlWelcome: ObservableObject {
    @Published var isShowing = false
    @Published var isAppReady = true
    @Published var isDemo = false
    @Published var mode: VirlWelcomeMode = .whole
    @Published var step: VirlWelcomeStep = .hello
    @Published var button: VirlWelcomeButton = .normal
    let liquid = LiquidPlayer()
    var buttonFrame: CGRect?

    func start(isDemo: Bool, mode: VirlWelcomeMode = .whole) {
        self.isDemo = isDemo
        self.mode = mode
        step = mode == .whole ? .hello : .name
        button = mode == .whole ? .blank : .normal
        liquid.reset()
        LiquidPipeline.shared.prepare()
        isShowing = true
    }

    func end() {
        isShowing = false
        isAppReady = true
        if !isDemo {
            UserDefaults.standard.set(true, forKey: welcomeDoneKey)
        }
    }
}

extension Model {
    func setupWelcome() {
        guard !isMac() else {
            return
        }
        guard !UserDefaults.standard.bool(forKey: welcomeDoneKey) else {
            askPhoneName()
            return
        }
        guard database.streams.isEmpty, !database.virl.isPaired() else {
            UserDefaults.standard.set(true, forKey: welcomeDoneKey)
            askPhoneName()
            return
        }
        welcome.isAppReady = false
        welcome.start(isDemo: false)
    }

    private func askPhoneName() {
        if database.virl.phoneName.isEmpty {
            welcome.start(isDemo: false, mode: .newName)
        }
    }

    func changePhoneName() {
        guard !isLive, !isRecording else {
            makeWarningToast(title: String(localized: "End your stream first"))
            return
        }
        welcome.start(isDemo: false, mode: .changeName)
    }

    func phoneTitle() -> String {
        database.virl.phoneName.isEmpty ? UIDevice.current.name : database.virl.phoneName
    }

    func savePhoneName(name: String) {
        database.virl.phoneName = String(name.trim().prefix(30)).trim()
        storeSettings()
        if welcome.isAppReady {
            refreshToolkit(force: true)
        }
    }

    func showWelcomeAgain() {
        guard !isLive, !isRecording else {
            makeWarningToast(title: String(localized: "End your stream first"))
            return
        }
        if showingPanel != .none {
            toggleShowingPanel(type: nil, panel: .none)
        }
        setVirlFullscreen(on: false)
        welcome.start(isDemo: true)
    }

    func usePhoneStream() {
        guard !welcome.isDemo else {
            return
        }
        if let existing = database.streams.first(where: { $0.id == database.virl.phoneStreamId }) {
            if existing !== stream {
                selectPhoneStream(stream: existing)
            }
            return
        }
        let stream = SettingsStream(name: makeUniqueName(name: String(localized: "My phone"),
                                                         existingNames: database.streams))
        stream.resolution = .r1920x1080
        stream.fps = 30
        stream.bitrate = VirlDataUse.balanced.bitrate()
        stream.codec = .h264avc
        stream.audioCodec = .aac
        stream.audioBitrate = 128_000
        stream.rateControl = .cbr
        stream.backgroundStreaming = true
        stream.chat.bttvEmotes = false
        stream.chat.ffzEmotes = false
        stream.chat.seventvEmotes = false
        database.streams.append(stream)
        database.virl.phoneStreamId = stream.id
        selectPhoneStream(stream: stream)
    }

    private func selectPhoneStream(stream: SettingsStream) {
        setCurrentStream(stream: stream)
        reloadStream()
        sceneUpdated(attachCamera: true, updateRemoteScene: false)
        storeSettings()
    }

    func setPhoneStreamUrl(server: String, key: String) {
        let server = server.trim().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        stream.url = "\(server)/\(key.trim())"
        reloadStreamIfEnabled(stream: stream)
        storeSettings()
    }

    func findPhoneStreamUrl(onCompleted: @escaping (Bool) -> Void) {
        let stream = stream
        if stream.twitchLoggedIn {
            TwitchApi(stream.twitchAccessToken)
                .getStreamKey(broadcasterId: stream.twitchChannelId) { key in
                    if let key {
                        self.setPhoneStreamUrl(server: twitchIngestUrl, key: key)
                    }
                    onCompleted(key != nil)
                }
        } else if stream.isYouTubeAuthorized() {
            getYouTubeApi(stream: stream) { youTubeApi in
                guard let youTubeApi else {
                    onCompleted(false)
                    return
                }
                youTubeApi.listLiveStreams {
                    guard case let .success(response) = $0, let item = response.items.first else {
                        onCompleted(false)
                        return
                    }
                    let info = item.cdn.ingestionInfo
                    self.setPhoneStreamUrl(server: info.ingestionAddress, key: info.streamName)
                    onCompleted(true)
                }
            }
        } else {
            onCompleted(false)
        }
    }

    func requestCameraAndMic() async -> (camera: Bool, mic: Bool) {
        let camera = await AVCaptureDevice.requestAccess(for: .video)
        let mic = await AVCaptureDevice.requestAccess(for: .audio)
        return (camera, mic)
    }

    func lightUpWelcomeButton() {
        welcome.button = .lit(since: Date())
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.7) {
            self.welcome.button = .normal
        }
    }
}
