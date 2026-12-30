import AVFoundation
import SwiftUI

private let nightBias: Float = -0.6
private let slowestNightFps = 24

@MainActor
class VirlNightState: ObservableObject {
    @Published var on = false
    var detector = NightDetector()
}

extension Model {
    func updateNightMode() {
        guard database.virl.nightMode, !isChatPhone(), !camera.isExposureAndIsoLocked,
              let device = cameraDevice, device.position != .unspecified,
              let level = NightDetector.level(iso: Double(device.iso),
                                              exposure: device.exposureDuration.seconds,
                                              aperture: Double(device.lensAperture),
                                              bias: Double(device.exposureTargetBias))
        else {
            stopNightMode()
            return
        }
        let isNight = virlNight.detector.update(time: ProcessInfo.processInfo.systemUptime, level: level)
        if isNight != virlNight.on {
            virlNight.on = isNight
            if isNight {
                makeToast(title: String(localized: "Night mode is on"),
                          subTitle: String(localized: "It turns off by itself when it's bright again."))
            } else {
                restoreCamera(device: device)
                makeToast(title: String(localized: "Night mode is off"),
                          subTitle: String(localized: "It's bright enough again."))
            }
        }
        if isNight {
            useNightCamera(device: device)
        }
    }

    func stopNightMode() {
        virlNight.detector.reset()
        guard virlNight.on else {
            return
        }
        virlNight.on = false
        if let device = cameraDevice {
            restoreCamera(device: device)
        }
        if database.virl.nightMode, camera.isExposureAndIsoLocked {
            makeToast(title: String(localized: "Night mode is off"),
                      subTitle: String(localized: "You set the ISO or exposure yourself."))
        }
    }

    private func normalFps() -> Int {
        currentFps ?? stream.fps
    }

    private func useNightCamera(device: AVCaptureDevice) {
        let fps = normalFps()
        let slowestFps = fps > 30 ? fps / 2 : slowestNightFps
        let duration = CMTime(value: 1, timescale: CMTimeScale(slowestFps))
        let isSupported = device.activeFormat.videoSupportedFrameRateRanges.contains {
            $0.minFrameRate <= Double(slowestFps) && $0.maxFrameRate >= Double(fps)
        }
        let changesFps = !stream.lowLightBoost && fps > slowestFps && isSupported
            && abs(device.activeVideoMaxFrameDuration.seconds - duration.seconds) > 0.0005
        let changesBias = camera.bias == 0 && abs(device.exposureTargetBias - nightBias) > 0.05
        guard changesFps || changesBias, (try? device.lockForConfiguration()) != nil else {
            return
        }
        if changesFps {
            device.activeVideoMaxFrameDuration = duration
        }
        if changesBias, nightBias >= device.minExposureTargetBias {
            device.setExposureTargetBias(nightBias)
        }
        device.unlockForConfiguration()
    }

    private func restoreCamera(device: AVCaptureDevice) {
        guard device.position != .unspecified, (try? device.lockForConfiguration()) != nil else {
            return
        }
        if !stream.lowLightBoost {
            device.activeVideoMaxFrameDuration = device.activeVideoMinFrameDuration
        }
        device.setExposureTargetBias(camera.bias)
        device.unlockForConfiguration()
    }
}
