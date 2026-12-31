import AVFoundation

@MainActor
class SteadyColorsState {
    let effect = SteadyColorsEffect()
    var device: AVCaptureDevice?
    var gainsObservation: NSKeyValueObservation?
    var lensObservation: NSKeyValueObservation?
    let brightnessEffect = SteadyBrightnessEffect()
    var brightnessDevice: AVCaptureDevice?
}

private func hostTime() -> Double {
    CMClockGetHostTimeClock().time.seconds
}

private func sendGains(device: AVCaptureDevice, effect: SteadyColorsEffect) {
    let gains = device.deviceWhiteBalanceGains
    effect.add(red: Double(gains.redGain),
               green: Double(gains.greenGain),
               blue: Double(gains.blueGain),
               time: hostTime())
}

extension Model {
    func setSteadyColors(on: Bool) {
        guard !on || allowPlus(reason: .steady) else {
            return
        }
        database.virl.steadyColors = on
        updateSteadyColors()
        sceneUpdated(updateRemoteScene: false)
    }

    func updateSteadyColors() {
        let device = isSteadyColorsWanted() ? cameraDevice : nil
        guard device != steadyColors.device else {
            return
        }
        steadyColors.device = device
        steadyColors.gainsObservation = nil
        steadyColors.lensObservation = nil
        steadyColors.effect.reset()
        guard let device else {
            return
        }
        let effect = steadyColors.effect
        sendGains(device: device, effect: effect)
        steadyColors.gainsObservation = device.observe(\.deviceWhiteBalanceGains) { device, _ in
            sendGains(device: device, effect: effect)
        }
        if device.isVirtualDevice {
            steadyColors.lensObservation = device.observe(\.activePrimaryConstituent) { _, _ in
                effect.lensChanged(time: hostTime())
            }
        }
    }

    func setSteadyBrightness(on: Bool) {
        guard !on || allowPlus(reason: .steady) else {
            return
        }
        database.virl.steadyBrightness = on
        updateSteadyBrightness()
        sceneUpdated(updateRemoteScene: false)
    }

    func updateSteadyBrightness() {
        let isWanted = database.virl.steadyBrightness && !camera.isExposureAndIsoLocked
            && camera.manualFocusPoint == nil && isSteadyColorSpace()
        let device = isWanted ? cameraDevice : nil
        guard device != steadyColors.brightnessDevice else {
            return
        }
        steadyColors.brightnessDevice = device
        steadyColors.brightnessEffect.setDevice(device: device)
    }

    private func isSteadyColorsWanted() -> Bool {
        database.virl.steadyColors && !camera.isWhiteBalanceLocked && isSteadyColorSpace()
    }

    private func isSteadyColorSpace() -> Bool {
        switch database.color.space {
        case .srgb, .p3D65:
            true
        case .hlgBt2020, .appleLog, .appleLog2:
            false
        }
    }
}
