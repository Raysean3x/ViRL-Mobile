import AVFoundation
import SwiftUI

private let followViewInterval = 0.25
private let defaultFieldOfView = 70.0

@MainActor
class VirlFollowState: ObservableObject {
    @Published var on = false
    @Published var subject: CGRect?
    @Published var gimbal: OsmoMobileState = .off
    @Published var batteryPercent: Int?
    @Published var cameraSupported = true
    @Published var learning = false
    let viewTimer = MainTimer()
    var hintShown = false
}

extension Model {
    func toggleFollowMe() {
        setFollowMe(on: !virlFollow.on)
    }

    func setFollowMe(on: Bool) {
        guard on != virlFollow.on else {
            return
        }
        virlFollow.on = on
        setQuickButton(type: .followMe, isOn: on)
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
    }

    func selectFollowSubject(x: Double, y: Double) {
        let x = isFrontCameraMirroredOnScreenOnly() ? 1 - x : x
        subjectFollower.select(point: CGPoint(x: x, y: y))
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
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
                                steerings: database.virl.followSteerings)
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
        } else if isLandscapeStreamAndPortraitUi() {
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
            self.virlFollow.subject = self.virlFollow.on ? box : nil
        }
    }

    nonisolated func subjectFollowerGimbal(state: OsmoMobileState) {
        DispatchQueue.main.async {
            self.virlFollow.gimbal = state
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
}
