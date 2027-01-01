import SwiftUI

let goLiveSplashScale = 0.68

struct GoLiveFillView: View {
    @ObservedObject var goLive: VirlGoLive

    var body: some View {
        if goLive.phase != .idle {
            ZStack {
                Color(red: 0.16, green: 0.08, blue: 0.22)
                LiquidView(player: goLive.fill)
                Color.black.opacity(0.3)
            }
            .transition(.opacity)
        }
    }
}

struct GoLiveGlowModifier: ViewModifier {
    @ObservedObject var goLive: VirlGoLive

    func body(content: Content) -> some View {
        content
            .background {
                if case let .splashing(since) = goLive.phase {
                    WelcomeGlowView(since: since)
                        .allowsHitTesting(false)
                }
            }
    }
}

struct GoLiveSplashView: View {
    let model: Model
    @ObservedObject var goLive: VirlGoLive
    @ObservedObject var state: VirlState

    private func splash(size: CGSize) -> some View {
        LiquidView(player: goLive.splash)
            .frame(width: size.width / goLiveSplashScale, height: size.height / goLiveSplashScale)
            .scaleEffect(goLiveSplashScale)
            .frame(width: size.width, height: size.height)
    }

    var body: some View {
        GeometryReader { metrics in
            ZStack {
                if case .splashing = goLive.phase {
                    splash(size: metrics.size)
                }
            }
            .onChange(of: state.connection) { connection in
                if connection == .connected {
                    model.goLiveConnected(size: metrics.size)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
