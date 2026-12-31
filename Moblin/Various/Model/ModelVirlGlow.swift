import SwiftUI

struct VirlGlow: Equatable {
    var kind: SettingsVirlActivity
    var previousKind: SettingsVirlActivity
    var changedAt: Date
    var waves: Double
    var timing: GlowTiming
    let startedAt: Date
}

@MainActor
class VirlGlowState: ObservableObject {
    @Published var glow: VirlGlow?
    var next: (kind: SettingsVirlActivity, amount: Int)?
    var bellY: CGFloat?
    let timer = MainTimer()
}

extension Model {
    func showGlow(kind: SettingsVirlActivity, amount: Int) {
        guard database.virl.edgeGlow, isAppActive, !showStealthMode,
              let strength = GlowStrength(activity: kind, amount: amount)
        else {
            return
        }
        let now = Date()
        guard var glow = edgeGlow.glow else {
            startGlow(kind: kind, strength: strength, now: now)
            return
        }
        let time = now.timeIntervalSince(glow.startedAt)
        guard !glow.timing.isQuick, !glow.timing.isClosing(time: time) else {
            edgeGlow.next = (kind, amount)
            return
        }
        if kind != glow.kind {
            glow.previousKind = glow.kind
            glow.kind = kind
            glow.changedAt = now
        }
        glow.waves = max(glow.waves, strength.waves)
        glow.timing.extend(time: time, seconds: strength.seconds)
        updateGlow(glow: glow, time: time)
    }

    func closeGlow() {
        edgeGlow.next = nil
        guard var glow = edgeGlow.glow, !glow.timing.isQuick else {
            return
        }
        let time = Date().timeIntervalSince(glow.startedAt)
        glow.timing.close(time: time)
        updateGlow(glow: glow, time: time)
    }

    private func startGlow(kind: SettingsVirlActivity, strength: GlowStrength, now: Date) {
        let isQuick = isVirlFullscreenShowing() && database.virl.fullscreenActivity
        let glow = VirlGlow(kind: kind,
                            previousKind: kind,
                            changedAt: now,
                            waves: strength.waves,
                            timing: GlowTiming(isQuick: isQuick, seconds: strength.seconds),
                            startedAt: now)
        updateGlow(glow: glow, time: 0)
    }

    private func updateGlow(glow: VirlGlow, time: Double) {
        edgeGlow.glow = glow
        edgeGlow.timer.startSingleShot(timeout: max(glow.timing.end() - time, 0)) { [weak self] in
            self?.finishGlow()
        }
    }

    private func finishGlow() {
        edgeGlow.glow = nil
        if let next = edgeGlow.next {
            edgeGlow.next = nil
            showGlow(kind: next.kind, amount: next.amount)
        }
    }
}
