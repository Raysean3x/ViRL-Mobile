import AVFoundation
import SwiftUI

private let followViewInterval = 0.25
private let defaultFieldOfView = 70.0
private let sizeZoomRate: Float = 0.6
private let largestSizeZoom = 4.0

@MainActor
class VirlFollowState: ObservableObject {
    @Published var on = false
    @Published var subject: CGRect?
    @Published var gimbal: OsmoMobileState = .off
    @Published var batteryPercent: Int?
    @Published var cameraSupported = true
    @Published var learning = false
    @Published var searching = false
    @Published var paused = false
    var size = FollowSize()
    var sizeZoomX: Float?
    var sizeCameraId: String?
    let viewTimer = MainTimer()
    var hintShown = false
    var released = false
}

extension Model {
    func toggleFollowMe() {
        setFollowMe(on: !virlFollow.on)
    }

    func setFollowMe(on: Bool) {
        guard on != virlFollow.on, !on || allowPlus(reason: .followMe) else {
            return
        }
        virlFollow.on = on
        setQuickButton(type: .followMe, isOn: on)
        virlFollow.paused = false
        virlFollow.released = false
        virlFollow.searching = false
        virlFollow.size.reset()
        if on {
            virlFollow.hintShown = false
            subjectFollower.delegate = self
            subjectFollower.start(settings: followSettings(), gimbalId: database.virl.followGimbalId)
            updateFollowView()
            virlFollow.viewTimer.startPeriodic(interval: followViewInterval) { [weak self] in
                self?.updateFollowView()
            }
            showFollowHint()
        } else {
            virlFollow.viewTimer.stop()
            virlFollow.subject = nil
            subjectFollower.stop()
            if !isGimbalNeededWithoutFollowing() || virlFollow.gimbal != .connected {
                subjectFollower.disconnect()
            }
        }
        updateHandSigns()
    }

    func selectFollowSubject(x: Double, y: Double) {
        let x = isFrontCameraMirroredOnScreenOnly() ? 1 - x : x
        let point = CGPoint(x: x, y: y)
        virlFollow.size.reset()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if virlFollow.paused {
            setFollowPaused(on: false)
        } else if virlFollow.subject?.contains(point) == true {
            releaseFollowSubject()
            return
        }
        virlFollow.released = false
        subjectFollower.select(point: point)
    }

    private func releaseFollowSubject() {
        virlFollow.released = true
        virlFollow.subject = nil
        subjectFollower.release()
    }

    func updateHandSigns() {
        let on = database.virl.handSigns && !virlState.hot && (virlFollow.on || isLive || isRecording)
        if on {
            subjectFollower.delegate = self
        }
        subjectFollower.setSigns(on: on)
    }

    private func setFollowPaused(on: Bool) {
        virlFollow.paused = on
        virlFollow.size.reset()
        subjectFollower.setPaused(on: on)
    }

    private func handleHandSign(sign: HandSign) {
        switch sign {
        case .palm:
            guard virlFollow.on else {
                return
            }
            if virlFollow.released {
                virlFollow.released = false
                subjectFollower.selectLargestPerson()
                makeToast(title: String(localized: "Following you again"))
                break
            }
            setFollowPaused(on: !virlFollow.paused)
            makeToast(title: virlFollow.paused
                ? String(localized: "Follow Me is paused")
                : String(localized: "Following you again"))
        case .peace:
            createStreamMarker()
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func keepSubjectSize(box: CGRect) {
        guard database.virl.followKeepSize, !virlFollow.paused, zoom.hasZoom,
              let device = cameraDevice
        else {
            return
        }
        if virlFollow.sizeZoomX != zoom.level.x || virlFollow.sizeCameraId != device.uniqueID {
            virlFollow.size.reset()
            virlFollow.sizeZoomX = zoom.level.x
            virlFollow.sizeCameraId = device.uniqueID
        }
        let minimum = Double(cameraZoomXMinimum)
        let maximum = max(min(Double(cameraZoomXMaximum), largestSizeZoom), minimum)
        guard let x = virlFollow.size.update(
            time: ProcessInfo.processInfo.systemUptime,
            height: box.height,
            zoom: device.videoZoomFactor * Double(cameraZoomLevelToXScale),
            limits: minimum ... maximum
        ) else {
            return
        }
        setSizeZoom(x: Float(x))
    }

    private func setSizeZoom(x: Float) {
        setZoomX(x: x, rate: sizeZoomRate)
        virlFollow.sizeZoomX = zoom.level.x
    }

    private func widenForSearch() {
        guard database.virl.followKeepSize, let startZoom = virlFollow.size.startZoom,
              zoom.level.x > Float(startZoom)
        else {
            return
        }
        setSizeZoom(x: Float(startZoom))
    }

    func updateFollowSettings() {
        subjectFollower.setSettings(settings: followSettings())
        if !isGimbalNeededWithoutFollowing(), !virlFollow.on {
            subjectFollower.disconnect()
        }
    }

    func learnGimbalDirections() {
        database.virl.followSteerings = [:]
        updateFollowSettings()
        setFollowMe(on: true)
    }

    func forgetGimbal() {
        database.virl.followGimbalId = nil
        database.virl.followSteerings = [:]
        setFollowMe(on: false)
        subjectFollower.disconnect()
        updateFollowSettings()
    }

    private func isGimbalNeededWithoutFollowing() -> Bool {
        database.virl.followTrigger || database.virl.gimbalAction != .nothing
    }

    private func performGimbalAction() {
        switch database.virl.gimbalAction {
        case .nothing:
            return
        case .flipCamera:
            flipVirlCamera()
        case .marker:
            createStreamMarker()
        case .record:
            toggleRecording()
        case .snapshot:
            takeSnapshot(age: 0, isChatBot: false, message: nil)
        case .mute:
            toggleMute()
            setQuickButton(type: .mute, isOn: audio.muted)
            makeToast(title: audio.muted ? String(localized: "Muted") : String(localized: "Unmuted"))
        case .hideAll:
            setHideAll(on: !virlState.hidden)
        case .nextScene:
            switchToNextSceneRoundRobin()
        case .torch:
            toggleTorch()
            setQuickButton(type: .torch, isOn: streamOverlay.isTorchOn)
        case .instantReplay:
            instantReplay()
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func followSettings() -> SubjectFollowerSettings {
        SubjectFollowerSettings(speed: database.virl.followSpeed,
                                steerings: database.virl.followSteerings,
                                findAgain: database.virl.followFindAgain)
    }

    private func updateFollowView() {
        let view = makeFollowView()
        if virlFollow.cameraSupported != (view != nil) {
            virlFollow.cameraSupported = view != nil
        }
        subjectFollower.setView(view: view)
    }

    private func makeFollowView() -> FollowView? {
        guard let device = cameraDevice else {
            return nil
        }
        let fieldOfView = Double(device.activeFormat.videoFieldOfView)
        let angle = fieldOfView > 0 ? fieldOfView : defaultFieldOfView
        let longSide = tan(angle / 2 * .pi / 180) / max(Double(device.videoZoomFactor), 1)
        let dimensions = stream.dimensions()
        let aspectRatio = Double(dimensions.width) / Double(dimensions.height)
        let tangentX = if aspectRatio < 1 {
            longSide * aspectRatio
        } else if isLandscapeStreamAndPortraitUi() || isUprightOnWideStream() {
            longSide * 9 / 16
        } else {
            longSide
        }
        let camera = device.position == .front ? "front" : "back"
        return FollowView(tangentX: tangentX,
                          tangentY: tangentX / aspectRatio,
                          camera: getVideoMirroredOnStream(device: device) ? camera + "Mirrored" : camera)
    }

    private func showFollowHint() {
        guard virlFollow.on, virlFollow.gimbal == .connected, !virlFollow.hintShown else {
            return
        }
        virlFollow.hintShown = true
        makeToast(title: String(localized: "Follow Me is on"),
                  subTitle: String(localized: "Tap a person or thing in the video to follow it."))
    }
}

extension Model: SubjectFollowerDelegate {
    nonisolated func subjectFollowerSubject(box: CGRect?) {
        DispatchQueue.main.async {
            let box = self.virlFollow.on && !self.virlFollow.released ? box : nil
            self.virlFollow.subject = box
            if let box {
                self.keepSubjectSize(box: box)
            }
        }
    }

    nonisolated func subjectFollowerGimbal(state: OsmoMobileState) {
        DispatchQueue.main.async {
            self.virlFollow.gimbal = state
            self.gimbalConnectionChanged()
            if state != .connected {
                self.virlFollow.batteryPercent = nil
                if state != .off, !self.virlFollow.on {
                    subjectFollower.disconnect()
                }
            }
            self.showFollowHint()
        }
    }

    nonisolated func subjectFollowerConnected(gimbalId: UUID) {
        DispatchQueue.main.async {
            self.database.virl.followGimbalId = gimbalId
        }
    }

    nonisolated func subjectFollowerBattery(percent: Int) {
        DispatchQueue.main.async {
            self.virlFollow.batteryPercent = percent
        }
    }

    nonisolated func subjectFollowerTrigger() {
        DispatchQueue.main.async {
            guard self.database.virl.followTrigger else {
                return
            }
            self.toggleFollowMe()
        }
    }

    nonisolated func subjectFollowerModeButton() {
        DispatchQueue.main.async {
            self.performGimbalAction()
        }
    }

    nonisolated func subjectFollowerSteering(camera: String, steering: FollowSteering?) {
        DispatchQueue.main.async {
            self.database.virl.followSteerings[camera] = steering
        }
    }

    nonisolated func subjectFollowerLearning(on: Bool) {
        DispatchQueue.main.async {
            self.virlFollow.learning = on
        }
    }

    nonisolated func subjectFollowerSearching(on: Bool) {
        DispatchQueue.main.async {
            self.virlFollow.searching = on
            if on {
                self.widenForSearch()
            }
        }
    }

    nonisolated func subjectFollowerSign(sign: HandSign) {
        DispatchQueue.main.async {
            self.handleHandSign(sign: sign)
        }
    }
}
