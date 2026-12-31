import SwiftUI

extension Animation {
    static let virlOpen = Animation.spring(response: 0.34, dampingFraction: 0.86)
}

@MainActor
private func subtle(_ transition: AnyTransition) -> AnyTransition {
    UIAccessibility.isReduceMotionEnabled ? .opacity : transition.combined(with: .opacity)
}

@MainActor
extension AnyTransition {
    static func virlPanel() -> AnyTransition {
        .asymmetric(insertion: subtle(.offset(y: 18)), removal: subtle(.offset(y: 10)))
    }

    static func virlBar() -> AnyTransition {
        subtle(.scale(scale: 0.96))
    }
}

private struct AppearModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let distance: CGFloat
    @State private var hasAppeared = false

    func body(content: Content) -> some View {
        content
            .opacity(hasAppeared ? 1 : 0)
            .offset(y: hasAppeared || reduceMotion ? 0 : distance)
            .onAppear {
                withAnimation(.virlOpen) {
                    hasAppeared = true
                }
            }
    }
}

extension View {
    func virlAppear(distance: CGFloat = 14) -> some View {
        modifier(AppearModifier(distance: distance))
    }
}
