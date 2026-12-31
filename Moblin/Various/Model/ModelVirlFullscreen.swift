import Foundation

extension Model {
    func setVirlFullscreen(on: Bool) {
        guard virlFullscreen != on else {
            return
        }
        if on {
            missedChats.count = 0
        }
        virlFullscreen = on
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
