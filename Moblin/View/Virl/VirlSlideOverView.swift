import SwiftUI

private let slide = Animation.spring(response: 0.36, dampingFraction: 0.84)
private let slideNanoseconds: UInt64 = 450_000_000
private let tabHeight: CGFloat = 56

private struct EdgeTabView<Content: View>: View {
    let edge: HorizontalEdge
    let progress: Double
    @ViewBuilder let content: () -> Content

    private func shape() -> UnevenRoundedRectangle {
        edge == .leading
            ? UnevenRoundedRectangle(bottomTrailingRadius: 14, topTrailingRadius: 14)
            : UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14)
    }

    private func alignment() -> Alignment {
        edge == .leading ? .leading : .trailing
    }

    var body: some View {
        ZStack(alignment: alignment()) {
            content()
                .foregroundStyle(.white)
                .frame(width: 28, height: tabHeight)
                .background {
                    shape()
                        .fill(.white.opacity(0.12))
                        .background(shape().fill(.black.opacity(0.5)))
                }
                .opacity(1 - progress)
            Capsule()
                .fill(.white.opacity(0.55))
                .frame(width: 4, height: 36)
                .padding(edge == .leading ? .leading : .trailing, 4)
                .opacity(progress)
        }
        .frame(width: 44, height: 72, alignment: alignment())
        .contentShape(Rectangle())
    }
}

struct VirlSlideOverView<Panel: View, Tab: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let edge: HorizontalEdge
    let panels: FullscreenPanels
    @Binding var isOpen: Bool
    let label: LocalizedStringKey
    @ViewBuilder let panel: () -> Panel
    @ViewBuilder let tab: () -> Tab
    @GestureState(resetTransaction: Transaction(animation: slide)) private var drag: CGFloat = 0
    @State private var isShowing = false

    private func direction() -> CGFloat {
        edge == .leading ? 1 : -1
    }

    private func progress() -> Double {
        let start: CGFloat = isOpen ? 1 : 0
        return Double(min(max(start + direction() * drag / panels.width, 0), 1))
    }

    private func setOpen(on: Bool) {
        if on != isOpen {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : slide) {
            isOpen = on
        }
    }

    private func swipe() -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($drag) { value, drag, _ in
                if drag != 0 || abs(value.translation.width) > abs(value.translation.height) {
                    drag = value.translation.width
                }
            }
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else {
                    return
                }
                let start: CGFloat = isOpen ? 1 : 0
                let end = start + direction() * value.predictedEndTranslation.width / panels.width
                setOpen(on: end > 0.5)
            }
    }

    private func slidingPanel(progress: Double) -> some View {
        panel()
            .frame(width: panels.width, height: panels.height, alignment: .bottom)
            .contentShape(Rectangle())
            .simultaneousGesture(swipe())
            .opacity(progress)
            .scaleEffect(reduceMotion ? 1 : 0.94 + 0.06 * progress,
                         anchor: edge == .leading ? .leading : .trailing)
            .offset(x: reduceMotion ? 0 : direction() * (progress - 1) * panels.width * 0.6)
            .allowsHitTesting(progress > 0.5)
    }

    private func hideLater() async {
        if isOpen || drag != 0 {
            isShowing = true
            return
        }
        try? await Task.sleep(nanoseconds: slideNanoseconds)
        if !Task.isCancelled {
            isShowing = false
        }
    }

    var body: some View {
        let progress = progress()
        ZStack(alignment: edge == .leading ? .leading : .trailing) {
            if isShowing || progress > 0 {
                slidingPanel(progress: progress)
            }
            EdgeTabView(edge: edge, progress: progress) {
                tab()
            }
            .offset(x: direction() * progress * (panels.width - 14))
            .gesture(swipe())
            .onTapGesture {
                setOpen(on: !isOpen)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(label)
            .accessibilityValue(isOpen ? "Open" : "Closed")
            .accessibilityAction {
                setOpen(on: !isOpen)
            }
        }
        .frame(height: panels.height)
        .padding(.bottom, panels.bottom)
        .frame(maxWidth: .infinity,
               maxHeight: .infinity,
               alignment: edge == .leading ? .bottomLeading : .bottomTrailing)
        .task(id: isOpen || drag != 0) {
            await hideLater()
        }
    }
}

struct VirlTabBadgeView: View {
    let image: String
    let count: Int

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: image)
                .font(.system(size: 13))
            if count > 0 {
                Text(count > 99 ? "99+" : String(count))
                    .font(.system(size: 10, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }
}
