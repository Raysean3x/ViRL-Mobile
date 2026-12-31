import SwiftUI

private let pulseSeconds = 0.9

private struct PulseModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPaused: Bool
    let smallestOpacity: Double
    let largestScale: Double
    @State private var isHigh = false

    private func isStill() -> Bool {
        isPaused || reduceMotion
    }

    func body(content: Content) -> some View {
        if isStill() {
            content
        } else {
            content
                .opacity(isHigh ? 1 : smallestOpacity)
                .scaleEffect(isHigh ? largestScale : 1)
                .animation(
                    .easeInOut(duration: pulseSeconds).repeatForever(autoreverses: true),
                    value: isHigh
                )
                .onAppear {
                    isHigh = true
                }
                .onDisappear {
                    isHigh = false
                }
        }
    }
}

private extension View {
    func pulse(isPaused: Bool, smallestOpacity: Double, largestScale: Double = 1) -> some View {
        modifier(PulseModifier(isPaused: isPaused,
                               smallestOpacity: smallestOpacity,
                               largestScale: largestScale))
    }
}

struct VirlVideoBorderView: View {
    @Environment(\.virlTheme) private var theme
    @ObservedObject var streamUptime: StreamUptimeProvider
    @ObservedObject var audio: AudioProvider
    @ObservedObject var state: VirlState

    private func muted() -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: VirlTheme.corner)
                .strokeBorder(.red.opacity(0.7), lineWidth: 14)
                .blur(radius: 9)
            RoundedRectangle(cornerRadius: VirlTheme.corner)
                .strokeBorder(.red, lineWidth: 5)
        }
        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
        .pulse(isPaused: state.powerSaving, smallestOpacity: 0.3)
    }

    var body: some View {
        let isLive = streamUptime.uptime != noValue
        ZStack {
            if audio.muted {
                muted()
            } else {
                RoundedRectangle(cornerRadius: VirlTheme.corner)
                    .strokeBorder(isLive ? VirlTheme.live : theme.colors().line, lineWidth: isLive ? 2 : 1)
            }
        }
        .allowsHitTesting(false)
    }
}

struct VirlMutedSymbolView: View {
    @ObservedObject var audio: AudioProvider
    @ObservedObject var state: VirlState

    var body: some View {
        ZStack {
            if audio.muted {
                Image(systemName: "microphone.slash")
                    .font(.system(size: 80))
                    .foregroundStyle(.red)
                    .padding(10)
                    .background(.black.opacity(0.75))
                    .cornerRadius(10)
                    .pulse(isPaused: state.powerSaving, smallestOpacity: 0.65, largestScale: 1.12)
                    .allowsHitTesting(false)
                    .accessibilityLabel("Muted")
                    .transition(.opacity)
            }
        }
        .animation(.virlOpen, value: audio.muted)
    }
}
