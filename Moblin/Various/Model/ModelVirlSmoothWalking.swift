import Foundation

private let gimbalGoneTimeout = 20.0

@MainActor
class SmoothWalkingState: ObservableObject {
    @Published var gimbalConnected = false
    var isDocked = false
    let gimbalGoneTimer = MainTimer()
}

extension Model {
    func setSmoothWalking(on: Bool) {
        database.virl.smoothWalking = on
        updateSmoothWalking()
    }

    func setSmoothWalkingStrength(mode: SettingsVideoStabilizationMode) {
        database.videoStabilizationMode = mode
        updateSmoothWalking()
    }

    func smoothWalkingMode() -> SettingsVideoStabilizationMode {
        database.virl.smoothWalking && !smoothWalking.gimbalConnected ? database.videoStabilizationMode : .off
    }

    func setGimbalDocked(on: Bool) {
        smoothWalking.isDocked = on
        gimbalConnectionChanged()
    }

    func gimbalConnectionChanged() {
        if smoothWalking.isDocked || virlFollow.gimbal == .connected {
            smoothWalking.gimbalGoneTimer.stop()
            setGimbalConnected(on: true)
        } else if smoothWalking.gimbalConnected {
            smoothWalking.gimbalGoneTimer.startSingleShot(timeout: gimbalGoneTimeout) { [weak self] in
                self?.setGimbalConnected(on: false)
            }
        }
    }

    func migrateVirlSmoothWalking() {
        guard database.virl.smoothVersion < virlSmoothVersion else {
            return
        }
        database.virl.smoothVersion = virlSmoothVersion
        if database.videoStabilizationMode == .off {
            database.videoStabilizationMode = .standard
        }
    }

    private func setGimbalConnected(on: Bool) {
        guard on != smoothWalking.gimbalConnected else {
            return
        }
        smoothWalking.gimbalConnected = on
        updateSmoothWalking()
    }
}
