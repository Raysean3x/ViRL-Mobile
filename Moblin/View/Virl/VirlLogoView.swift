import SwiftUI

private struct LogoHalf: Shape {
    let isLeft: Bool

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / 46, rect.height / 41.1)
        let points: [(CGFloat, CGFloat)] = isLeft
            ? [(0, 1.1), (11.2, 1.1), (23, 25.6), (23, 41.1), (18.4, 41.1)]
            : [(46, 1.1), (34.8, 1.1), (23, 25.6), (23, 41.1), (27.6, 41.1)]
        return Path { path in
            path.addLines(points.map {
                CGPoint(x: rect.minX + $0.0 * scale, y: rect.minY + $0.1 * scale)
            })
            path.closeSubpath()
        }
    }
}

struct VirlLogoView: View {
    let height: CGFloat

    private func gradient(_ top: Color, _ bottom: Color) -> LinearGradient {
        LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        let scale = height / 41.1
        ZStack(alignment: .top) {
            LogoHalf(isLeft: true)
                .fill(gradient(.white, Color(red: 0.827, green: 0.855, blue: 0.910)))
            LogoHalf(isLeft: false)
                .fill(gradient(Color(red: 0.765, green: 0.796, blue: 0.867),
                               Color(red: 0.549, green: 0.592, blue: 0.690)))
            Circle()
                .fill(Color(red: 1, green: 0.231, blue: 0.231))
                .frame(width: 11.4 * scale, height: 11.4 * scale)
        }
        .frame(width: 46 * scale, height: height)
        .accessibilityHidden(true)
    }
}

struct VirlLogoNameView: View {
    var body: some View {
        VStack(spacing: 10) {
            VirlLogoView(height: 48)
            Text(verbatim: "ViRL Mobile")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
    }
}
