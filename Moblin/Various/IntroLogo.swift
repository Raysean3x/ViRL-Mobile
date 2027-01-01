import Foundation

private let videoLongSide = 2152.0
private let videoShortSide = 990.0
private let logoUnits = 92.0
private let outline: [(Double, Double)] = [
    (9, 13),
    (20.2, 13),
    (32, 37.5),
    (43.8, 13),
    (55, 13),
    (36.6, 53),
    (27.4, 53),
]

struct IntroLogo {
    static let zoomX = 32.0
    static let zoomY = 45.0
    static let wholeZoom = 27.0
    private let unit: Double
    private let centerX: Double
    private let centerY: Double

    init(width: Double, height: Double) {
        let isPortrait = height > width
        let scale = max(width / (isPortrait ? videoShortSide : videoLongSide),
                        height / (isPortrait ? videoLongSide : videoShortSide))
        unit = videoShortSide * scale / logoUnits
        centerX = width / 2
        centerY = height / 2
    }

    func anchorY() -> Double {
        centerY + (Self.zoomY - 33) * unit
    }

    func points(zoom: Double) -> [CGPoint] {
        outline.map { place(x: $0.0, y: $0.1, zoom: zoom) }
    }

    func dot(zoom: Double) -> CGRect {
        let center = place(x: 32, y: 17.6, zoom: zoom)
        let radius = 5.7 * unit * zoom
        return CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
    }

    private func place(x: Double, y: Double, zoom: Double) -> CGPoint {
        CGPoint(x: centerX + (x - Self.zoomX) * unit * zoom,
                y: anchorY() + (y - Self.zoomY) * unit * zoom)
    }
}
