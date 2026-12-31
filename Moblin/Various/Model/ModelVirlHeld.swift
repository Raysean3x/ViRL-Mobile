import CoreMotion
import UIKit

private let updateInterval = 0.2

@MainActor
class VirlHeld {
    let motion = CMMotionManager()
    var orientation = HeldOrientation()
}

extension Model {
    private func keepsPictureLevel() -> Bool {
        !stream.portrait && (database.autoRotateToPortrait || database.portrait) && !isChatPhone() && !isMac()
    }

    func updateHeldTracking() {
        let isWanted = keepsPictureLevel()
        guard isWanted != held.motion.isAccelerometerActive, held.motion.isAccelerometerAvailable else {
            return
        }
        guard isWanted else {
            held.motion.stopAccelerometerUpdates()
            held.orientation = HeldOrientation()
            return
        }
        held.motion.accelerometerUpdateInterval = updateInterval
        held.motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let data else {
                return
            }
            let (x, y, now) = (data.acceleration.x, data.acceleration.y, data.timestamp)
            MainActor.assumeIsolated {
                self?.handleHeld(x: x, y: y, now: now)
            }
        }
    }

    func heldDeviceOrientation() -> UIDeviceOrientation? {
        guard keepsPictureLevel() else {
            return nil
        }
        return switch held.orientation.side {
        case .upright:
            .portrait
        case .landscapeLeft:
            .landscapeLeft
        case .landscapeRight:
            .landscapeRight
        case nil:
            nil
        }
    }

    func isUprightOnWideStream() -> Bool {
        heldDeviceOrientation() == .portrait
    }

    func updateLevelPicture() {
        guard let scene = getSelectedScene() else {
            return
        }
        media.setFillFrame(on: getFillFrame(scene: scene))
    }

    func migrateVirlTurning() {
        guard database.virl.turnVersion < virlTurnVersion else {
            return
        }
        database.virl.turnVersion = virlTurnVersion
        database.autoRotateToPortrait = true
    }

    private func handleHeld(x: Double, y: Double, now: Double) {
        if held.orientation.update(x: x, y: y, now: now) {
            updateOrientation()
        }
    }
}
