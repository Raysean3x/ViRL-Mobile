import UIKit

private let turnBackNanoseconds: UInt64 = 600_000_000

extension Model {
    func setVirlFullscreen(on: Bool) {
        guard virlFullscreen != on else {
            return
        }
        let turned = turnsForFullscreen()
        virlFullscreen = on
        updateIsPortrait()
        guard turned, orientation.isPortrait else {
            updateOrientationLock()
            return
        }
        AppDelegate.orientationLock = .portrait
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: turnBackNanoseconds)
            updateOrientationLock()
        }
    }

    func isVirlFullscreenShowing() -> Bool {
        virlFullscreen && showingPanel == .none
    }

    func selectFullscreenTab(tab: VirlTab) {
        if tab == .controls {
            setVirlFullscreen(on: false)
        } else {
            selectVirlTab(tab: tab)
        }
    }
}
