import SwiftUI

private let glowDepth = 13.0
private let shineDepth = 7.2
private let blendSeconds = 0.6
private let fallbackStart = 0.44

private struct Layer {
    let size: Double
    let opacity: Double
    let phase: Double
}

private let layers = [
    Layer(size: 2.5, opacity: 0.13, phase: 0),
    Layer(size: 1.9, opacity: 0.17, phase: 0.5),
    Layer(size: 1.4, opacity: 0.24, phase: 1),
    Layer(size: 1, opacity: 0.42, phase: 1.5),
    Layer(size: 0.55, opacity: 0.75, phase: 2),
]

@MainActor
private func screenCornerRadius() -> Double {
    guard isPhone(), let insets = getWindow()?.safeAreaInsets else {
        return 18
    }
    return insets.bottom > 0 ? 55 : 8
}

private struct GlowCanvasView: View {
    let glow: VirlGlow
    let time: Double
    let blend: Double
    let isStill: Bool
    let startY: CGFloat?
    let radius: Double

    private func innerPoint(edge: GlowEdge, index: Int, depth: Double) -> CGPoint {
        let point = edge.points[index]
        return CGPoint(x: point.x + point.inwardX * depth, y: point.y + point.inwardY * depth)
    }

    private func drawLayer(context: GraphicsContext,
                           edge: GlowEdge,
                           outer: Path,
                           layer: Layer,
                           flow: GlowFlow)
    {
        var path = outer
        let inner = edge.points.indices.map { index in
            let depth = edge.depth(index: index,
                                   time: isStill ? 0 : time,
                                   flow: flow,
                                   size: glowDepth * glow.waves * layer.size,
                                   phase: layer.phase)
            return innerPoint(edge: edge, index: index, depth: depth)
        }
        path.addLines(inner)
        path.closeSubpath()
        let opacity = layer.opacity * flow.opacity
        let style = FillStyle(eoFill: true)
        if blend < 1 {
            let color = glow.previousKind.color().opacity(opacity * (1 - blend))
            context.fill(path, with: .color(color), style: style)
        }
        context.fill(path, with: .color(glow.kind.color().opacity(opacity * blend)), style: style)
    }

    private func drawShine(context: GraphicsContext, edge: GlowEdge, flow: GlowFlow) {
        let depths = edge.points.indices.map { index in
            edge.depth(index: index, time: time, flow: flow, size: shineDepth * glow.waves, phase: 2)
        }
        for index in edge.points.indices {
            let shine = edge.shine(index: index, time: time)
            guard shine > 0.04, depths[index] > 2 else {
                continue
            }
            let next = (index + 1) % edge.points.count
            var path = Path()
            path.move(to: innerPoint(edge: edge, index: index, depth: depths[index]))
            path.addLine(to: innerPoint(edge: edge, index: next, depth: depths[next]))
            context.stroke(path,
                           with: .color(.white.opacity(0.5 * shine * flow.opacity)),
                           style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
    }

    private func draw(context: GraphicsContext, size: CGSize) {
        let edge = GlowEdge(width: size.width,
                            height: size.height,
                            radius: radius,
                            startY: startY ?? size.height * fallbackStart)
        let flow = isStill
            ? GlowFlow(front: 2, tail: -1, opacity: glow.timing.stillOpacity(time: time))
            : glow.timing.flow(time: time)
        var outer = Path()
        outer.addLines(edge.points.map { CGPoint(x: $0.x, y: $0.y) })
        outer.closeSubpath()
        for layer in layers {
            drawLayer(context: context, edge: edge, outer: outer, layer: layer, flow: flow)
        }
        if !isStill {
            drawShine(context: context, edge: edge, flow: flow)
        }
    }

    var body: some View {
        Canvas { context, size in
            draw(context: context, size: size)
        }
    }
}

struct VirlEdgeGlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: Model
    @ObservedObject var edgeGlow: VirlGlowState
    @ObservedObject var state: VirlState

    private func startY() -> CGFloat? {
        model.isVirlFullscreenShowing() ? edgeGlow.bellY : nil
    }

    var body: some View {
        if let glow = edgeGlow.glow {
            TimelineView(.animation(minimumInterval: 1 / 60)) { timeline in
                GlowCanvasView(glow: glow,
                               time: max(timeline.date.timeIntervalSince(glow.startedAt), 0),
                               blend: min(
                                   max(timeline.date.timeIntervalSince(glow.changedAt) / blendSeconds, 0),
                                   1
                               ),
                               isStill: reduceMotion || state.powerSaving,
                               startY: startY(),
                               radius: screenCornerRadius())
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

struct VirlBellPositionView: View {
    let edgeGlow: VirlGlowState

    var body: some View {
        GeometryReader { metrics in
            let middle = metrics.frame(in: .global).midY
            Color.clear
                .onAppear {
                    edgeGlow.bellY = middle
                }
                .onChange(of: middle) { middle in
                    edgeGlow.bellY = middle
                }
        }
    }
}
