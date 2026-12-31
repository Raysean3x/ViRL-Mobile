import Foundation

private let coolDownSeconds = 60.0

extension Model {
    func virlThermalStateChanged(state: ProcessInfo.ThermalState) {
        guard database.virl.heatProtection else {
            if state == .critical {
                makeFlameRedToast()
            }
            return
        }
        switch state {
        case .serious:
            startCoolingDown()
        case .critical:
            startCoolingDown()
            setFollowMe(on: false)
            if streamOverlay.isTorchOn {
                toggleTorch()
                setQuickButton(type: .torch, isOn: false)
            }
            makeWarningToast(title: String(localized: "Your phone is very hot"),
                             subTitle: String(localized: "Get it out of the sun or into some moving air."),
                             vibrate: true)
        default:
            finishCoolingDownLater()
        }
    }

    private func startCoolingDown() {
        virlState.coolTimer.stop()
        guard !virlState.hot else {
            return
        }
        virlState.hot = true
        updateClipBuffering()
        if !virlState.powerSaving {
            virlState.dimmedByHeat = true
            setPowerSaving(on: true, quiet: true)
        }
        makeWarningToast(
            title: String(localized: "Your phone is getting hot"),
            subTitle: String(
                localized: "The screen is dimmed and paused to cool it down. Your video keeps going."
            )
        )
    }

    private func finishCoolingDownLater() {
        guard virlState.hot else {
            return
        }
        virlState.coolTimer.startSingleShot(timeout: coolDownSeconds) { [weak self] in
            self?.finishCoolingDown()
        }
    }

    private func finishCoolingDown() {
        virlState.hot = false
        updateClipBuffering()
        guard virlState.dimmedByHeat else {
            return
        }
        virlState.dimmedByHeat = false
        setPowerSaving(on: false, quiet: true)
        makeToast(title: String(localized: "Your phone cooled down"))
    }
}
