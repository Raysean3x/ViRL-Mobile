import SwiftUI

private let fillLimitSeconds = 20.0
private let splashSeconds = 2.8

enum VirlGoLivePhase: Equatable {
    case idle
    case filling
    case splashing(since: Date)
}

@MainActor
class VirlGoLive: ObservableObject {
    @Published private(set) var phase: VirlGoLivePhase = .idle
    let fill = LiquidPlayer()
    let splash = LiquidPlayer()
    private var round = 0

    func start() {
        round += 1
        LiquidPipeline.shared.prepare()
        fill.reset()
        fill.stage.rise(to: 0.9, seconds: 3.5, time: 0)
        phase = .filling
        cancel(after: fillLimitSeconds)
    }

    func connected(x: Double, y: Double) {
        guard phase == .filling else {
            return
        }
        round += 1
        fill.stage.rise(to: 1.4, seconds: 0.3, time: fill.now())
        splash.reset()
        splash.stage.burst(x: x, y: y, time: 0)
        phase = .splashing(since: Date())
        cancel(after: splashSeconds)
    }

    func cancel() {
        guard phase != .idle else {
            return
        }
        withAnimation(.easeOut(duration: 0.6)) {
            phase = .idle
        }
    }

    private func cancel(after seconds: Double) {
        let round = round
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            if self.round == round {
                self.cancel()
            }
        }
    }
}

extension Model {
    func startGoLiveLiquid() {
        guard !virlState.powerSaving, !UIAccessibility.isReduceMotionEnabled, !welcome.isShowing else {
            return
        }
        goLive.start()
    }

    func goLiveConnected(size: CGSize) {
        guard goLive.phase == .filling else {
            return
        }
        let frame = welcome.buttonFrame ?? CGRect(x: size.width / 2, y: size.height, width: 0, height: 0)
        let unit = max(min(size.width, size.height), 1) / 2
        goLive.connected(x: Double((frame.midX - size.width / 2) / unit) / goLiveSplashScale,
                         y: Double((frame.midY - size.height / 2) / unit) / goLiveSplashScale)
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }
}
