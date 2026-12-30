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
            if !database.virl.followTrigger || virlFollow.gimbal != .connected {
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
        if !database.virl.followTrigger, !virlFollow.on {
            subjectFollower.disconnect()
        }
    }

    func forgetGimbal() {
        database.virl.followGimbalId = nil
        database.virl.followTiltReversed = nil
        setFollowMe(on: false)
        subjectFollower.disconnect()
        updateFollowSettings()
    }

    private func followSettings() -> SubjectFollowerSettings {
        SubjectFollowerSettings(speed: database.virl.followSpeed,
                                panReversed: database.virl.followPanReversed,
                                tiltReversed: database.virl.followTiltReversed)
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
        return FollowView(tangentX: tangentX,
                          tangentY: tangentX / aspectRatio,
                          mirrored: getVideoMirroredOnStream(device: device),
                          front: device.position == .front)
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

    nonisolated func subjectFollowerTiltReversed(reversed: Bool) {
        DispatchQueue.main.async {
            self.database.virl.followTiltReversed = reversed
        }
    }
}
