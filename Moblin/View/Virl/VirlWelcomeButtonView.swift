import SwiftUI

private let colors = [
    Color(red: 0.48, green: 0.24, blue: 1),
    Color(red: 0.95, green: 0.24, blue: 0.63),
    Color(red: 1, green: 0.54, blue: 0.24),
    Color(red: 0.95, green: 0.24, blue: 0.63),
    Color(red: 0.48, green: 0.24, blue: 1),
]

private func fade(age: Double, from: Double, to: Double) -> Double {
    1 - min(max((age - from) / (to - from), 0), 1)
}

struct VirlWelcomeFillView: View {
    @ObservedObject var welcome: VirlWelcome

    var body: some View {
        switch welcome.button {
        case .normal:
            EmptyView()
        case .blank:
            VirlTheme.tile
        case let .lit(since):
            TimelineView(.animation(minimumInterval: 1 / 60)) { timeline in
                let age = max(timeline.date.timeIntervalSince(since), 0)
                let shift = 0.5 * sin(2.6 * age)
                LinearGradient(colors: colors,
                               startPoint: UnitPoint(x: shift - 0.6, y: 0),
                               endPoint: UnitPoint(x: shift + 1.6, y: 1))
                    .opacity(fade(age: age, from: 1.4, to: 2.6))
            }
        }
    }
}

struct VirlWelcomeLabelModifier: ViewModifier {
    @ObservedObject var welcome: VirlWelcome

    func body(content: Content) -> some View {
        content
            .opacity(welcome.button == .blank ? 0 : 1)
            .scaleEffect(welcome.button == .blank ? 0.3 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.5).delay(0.1),
                       value: welcome.button == .blank)
    }
}

private struct WelcomeGlowView: View {
    let since: Date

    private func glow(color: Color, age: Double, turn: Double) -> some View {
        let strength = fade(age: age, from: 1.5, to: 2.6)
        let angle = 3.2 * age + turn
        return RoundedRectangle(cornerRadius: VirlTheme.corner)
            .fill(color.opacity(0.85 * strength))
            .blur(radius: 16)
            .offset(x: 16 * cos(angle), y: 9 * sin(angle))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { timeline in
            let age = max(timeline.date.timeIntervalSince(since), 0)
            ZStack {
                glow(color: colors[0], age: age, turn: 0)
                glow(color: colors[1], age: age, turn: 2.1)
                glow(color: colors[2], age: age, turn: 4.2)
            }
        }
    }
}

struct VirlWelcomeGlowModifier: ViewModifier {
    @ObservedObject var welcome: VirlWelcome
    @State private var jump = 1.0

    private func isLit() -> Bool {
        if case .lit = welcome.button {
            true
        } else {
            false
        }
    }

    func body(content: Content) -> some View {
        content
            .background {
                if case let .lit(since) = welcome.button {
                    WelcomeGlowView(since: since)
                }
            }
            .scaleEffect(jump)
            .onChange(of: isLit()) { isLit in
                guard isLit else {
                    return
                }
                jump = 1.28
                withAnimation(.spring(response: 0.42, dampingFraction: 0.3)) {
                    jump = 1
                }
            }
    }
}

struct VirlWelcomeButtonFrameView: View {
    let welcome: VirlWelcome

    var body: some View {
        GeometryReader { metrics in
            let frame = metrics.frame(in: .global)
            Color.clear
                .onAppear {
                    welcome.buttonFrame = frame
                }
                .onChange(of: frame) { frame in
                    welcome.buttonFrame = frame
                }
        }
    }
}
