import SwiftUI

private struct Layer {
    let size: Double
    let opacity: Double
    let phase: Double
}

private let layers = [
    Layer(size: 1.5, opacity: 0.35, phase: 0),
    Layer(size: 1.2, opacity: 0.6, phase: 0.8),
    Layer(size: 1, opacity: 1, phase: 1.7),
]
private let rows = 14

extension SlideColor {
    init(color: Color) {
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.init(red: red, green: green, blue: blue)
    }

    func color() -> Color {
        Color(red: red, green: green, blue: blue)
    }
}

struct VirlEndSlideView: View {
    let slide: EndSlide
    let start: SlideColor
    let isStill: Bool

    private func edge(size: CGSize, progress: Double, time: Double, wave: Double,
                      phase: Double) -> [CGPoint]
    {
        (0 ... rows).map { row in
            let y = Double(row) / Double(rows)
            let offset = isStill ? 0 : wave * EndSlide.wave(
                y: y,
                time: time,
                progress: progress,
                phase: phase
            )
            return CGPoint(x: size.width * progress + offset, y: size.height * y)
        }
    }

    private func draw(context: GraphicsContext, size: CGSize, now: Date) {
        let progress = slide.progress(now: now)
        guard progress > 0 else {
            return
        }
        let time = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)
        for (index, layer) in layers.enumerated() {
            let points = edge(
                size: size,
                progress: progress,
                time: time,
                wave: layer.size,
                phase: layer.phase
            )
            var path = Path()
            path.addLines([CGPoint.zero] + points + [CGPoint(x: 0, y: size.height)])
            path.closeSubpath()
            let ahead = index == layers.count - 1 ? 0 : 0.14
            let color = EndSlide.color(progress: progress + ahead, start: start).color()
            context.fill(path, with: .color(color.opacity(layer.opacity)))
            if ahead == 0 {
                var line = Path()
                line.addLines(points)
                context.stroke(line, with: .color(.white.opacity(0.4)), lineWidth: 1.5)
            }
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { timeline in
            Canvas { context, size in
                draw(context: context, size: size, now: timeline.date)
            }
        }
        .allowsHitTesting(false)
    }
}
