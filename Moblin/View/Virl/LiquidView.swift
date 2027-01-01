import SwiftUI

private struct LiquidMetalRepresentable: UIViewRepresentable {
    let player: LiquidPlayer

    func makeUIView(context _: Context) -> LiquidMetalView {
        LiquidMetalView(player: player)
    }

    func updateUIView(_: LiquidMetalView, context _: Context) {}
}

private struct SimpleLiquidView: View {
    let player: LiquidPlayer

    private func draw(context: GraphicsContext, size: CGSize) {
        let time = player.now()
        guard player.stage.isCovered(time: time) else {
            return
        }
        let top = size.height * (1 - player.stage.level(time: time))
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        for x in stride(from: 0, through: size.width + 20, by: 20) {
            let wave = 9 * sin(x / 90 + 2.2 * time) + 5 * sin(x / 47 - 3.1 * time)
            path.addLine(to: CGPoint(x: x, y: top + wave))
        }
        path.addLine(to: CGPoint(x: size.width + 20, y: size.height))
        path.closeSubpath()
        let colors = Gradient(colors: [
            Color(red: 0.48, green: 0.24, blue: 1),
            Color(red: 0.95, green: 0.24, blue: 0.63),
            Color(red: 1, green: 0.54, blue: 0.24),
        ])
        context.fill(path, with: .linearGradient(colors,
                                                 startPoint: .zero,
                                                 endPoint: CGPoint(x: size.width, y: size.height)))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { _ in
            Canvas { context, size in
                draw(context: context, size: size)
            }
        }
    }
}

struct LiquidView: View {
    let player: LiquidPlayer
    @ObservedObject private var pipeline = LiquidPipeline.shared

    var body: some View {
        ZStack {
            if pipeline.hasFailed {
                SimpleLiquidView(player: player)
            } else {
                LiquidMetalRepresentable(player: player)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
