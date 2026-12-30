import CoreGraphics
import MapKit
import UIKit

private extension GameMapColor {
    func cgColor(alpha: Double = 1) -> CGColor {
        CGColor(red: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
    }
}

private let white = GameMapColor(0xFFFFFF)
private let gold = GameMapColor(0xC89B3C)

private func makeContext(width: Double, height: Double) -> CGContext? {
    let width = Int(width)
    let height = Int(height)
    guard width > 0, height > 0 else {
        return nil
    }
    return CGContext(data: nil,
                     width: width,
                     height: height,
                     bitsPerComponent: 8,
                     bytesPerRow: width * 4,
                     space: CGColorSpaceCreateDeviceRGB(),
                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
}

func makeGameMapGround(image: CGImage, look: GameMapLook) -> CGImage? {
    guard let context = makeContext(width: Double(image.width), height: Double(image.height)) else {
        return nil
    }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard let data = context.data else {
        return nil
    }
    let count = image.width * image.height * 4
    paintGameMap(pixels: UnsafeMutableBufferPointer(start: data.assumingMemoryBound(to: UInt8.self),
                                                    count: count),
                 width: image.width,
                 look: look)
    return context.makeImage()
}

func makeGameMapRoute(pieces: [[CGPoint]], size: CGSize, lineWidth: Double, look: GameMapLook) -> CGImage? {
    guard !pieces.isEmpty, let context = makeContext(width: size.width, height: size.height) else {
        return nil
    }
    let palette = look.palette()
    let path = CGMutablePath()
    for piece in pieces {
        path.addLines(between: piece)
    }
    context.setLineJoin(.round)
    if palette.dashes.isEmpty {
        context.setLineCap(.round)
        context.addPath(path)
        context.setStrokeColor(palette.routeEdge.cgColor())
        context.setLineWidth(lineWidth * 1.5)
        context.strokePath()
    } else {
        context.setLineDash(phase: 0, lengths: palette.dashes.map { CGFloat($0 * lineWidth) })
    }
    context.addPath(path)
    context.setStrokeColor(palette.route.cgColor())
    context.setLineWidth(lineWidth)
    context.strokePath()
    return context.makeImage()
}

private func makeShape(palette: GameMapPalette, size: CGSize, inset: Double) -> CGPath {
    let rect = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
    let radius: Double
    switch palette.shape {
    case .round:
        return CGPath(ellipseIn: rect, transform: nil)
    case .wide:
        radius = size.height * 0.07
    case .square:
        radius = size.height * 0.02
    }
    return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func makeGameMapMask(size: CGSize, look: GameMapLook) -> CGImage? {
    guard let context = makeContext(width: size.width, height: size.height) else {
        return nil
    }
    context.addPath(makeShape(palette: look.palette(), size: size, inset: 0))
    context.setFillColor(white.cgColor())
    context.fillPath()
    return context.makeImage()
}

func makeGameMapFrame(size: CGSize, playerY: Double, look: GameMapLook) -> CGImage? {
    guard let context = makeContext(width: size.width, height: size.height) else {
        return nil
    }
    let palette = look.palette()
    let shape = makeShape(palette: palette, size: size, inset: 0)
    context.addPath(shape)
    context.clip()
    let height = size.height
    if palette.grid {
        for part in [0.25, 0.5, 0.75] {
            context.move(to: CGPoint(x: size.width * part, y: 0))
            context.addLine(to: CGPoint(x: size.width * part, y: height))
            context.move(to: CGPoint(x: 0, y: height * part))
            context.addLine(to: CGPoint(x: size.width, y: height * part))
        }
        context.setStrokeColor(GameMapColor(0).cgColor(alpha: 0.24))
        context.setLineWidth(max(height / 300, 1))
        context.strokePath()
    }
    if palette.rings {
        for part in [0.25, 0.5, 0.75] {
            let radius = height * part
            context.addEllipse(in: CGRect(x: size.width / 2 - radius,
                                          y: playerY - radius,
                                          width: radius * 2,
                                          height: radius * 2))
        }
        context.setStrokeColor(palette.frame.cgColor(alpha: 0.45))
        context.setLineWidth(max(height / 300, 1))
        context.strokePath()
    }
    let border = height * 0.022
    context.addPath(makeShape(palette: palette, size: size, inset: border / 2))
    context.setStrokeColor(palette.frame.cgColor())
    context.setLineWidth(border)
    context.strokePath()
    if look == .quest {
        context.addPath(makeShape(palette: palette, size: size, inset: border * 1.25))
        context.setStrokeColor(gold.cgColor())
        context.setLineWidth(border / 2)
        context.strokePath()
    }
    return context.makeImage()
}

func makeGameMapArrow(height: Double, look: GameMapLook) -> CGImage? {
    let palette = look.palette()
    let side = height * 0.055
    guard let context = makeContext(width: side * 4, height: side * 4) else {
        return nil
    }
    context.translateBy(x: side * 2, y: side * 2)
    context.setLineJoin(.round)
    context.setFillColor(palette.arrow.cgColor())
    let isBright = look == .visor
    context.setStrokeColor(isBright ? palette.land.cgColor() : palette.frame.cgColor())
    context.setLineWidth(max(height / 150, 1.5))
    switch palette.arrowShape {
    case .sharp:
        context.addLines(between: [
            CGPoint(x: 0, y: side * 1.25),
            CGPoint(x: side, y: -side),
            CGPoint(x: 0, y: -side * 0.5),
            CGPoint(x: -side, y: -side),
        ])
        context.closePath()
        context.drawPath(using: .fillStroke)
    case .round:
        context.addLines(between: [
            CGPoint(x: 0, y: side * 1.6),
            CGPoint(x: side * 0.6, y: side * 0.6),
            CGPoint(x: -side * 0.6, y: side * 0.6),
        ])
        context.closePath()
        context.fillPath()
        context.setStrokeColor(white.cgColor())
        context.addEllipse(in: CGRect(x: -side * 0.8, y: -side * 0.8, width: side * 1.6, height: side * 1.6))
        context.drawPath(using: .fillStroke)
    case .block:
        let unit = side / 2
        for (row, width) in [1, 3, 5, 1, 1].enumerated() {
            for column in 0 ..< width {
                context.fill(CGRect(x: (Double(column) - Double(width) / 2) * unit,
                                    y: (1.5 - Double(row)) * unit,
                                    width: unit * 1.05,
                                    height: unit * 1.05))
            }
        }
    }
    return context.makeImage()
}

func makeGameMapDestination(height: Double, look: GameMapLook) -> CGImage? {
    let radius = height * 0.04
    guard let context = makeContext(width: radius * 3, height: radius * 3) else {
        return nil
    }
    let palette = look.palette()
    context.addEllipse(in: CGRect(x: radius / 2, y: radius / 2, width: radius * 2, height: radius * 2))
    context.setFillColor(palette.route.cgColor())
    context.setStrokeColor(look == .battle ? palette.frame.cgColor() : white.cgColor())
    context.setLineWidth(max(height / 120, 1.5))
    context.drawPath(using: .fillStroke)
    return context.makeImage()
}

func makeGameMapText(_ text: String, height: Double, look: GameMapLook, isPill: Bool) -> CGImage? {
    let palette = look.palette()
    let edge = look == .visor ? palette.land : palette.frame
    let note = NSAttributedString(string: text, attributes: [
        .font: UIFont.monospacedDigitSystemFont(ofSize: height * (isPill ? 0.075 : 0.08), weight: .bold),
        .foregroundColor: UIColor.white,
        .strokeColor: UIColor(cgColor: edge.cgColor()),
        .strokeWidth: isPill ? 0 : -6,
    ])
    let textSize = note.size()
    let padding = isPill ? height * 0.05 : height * 0.01
    let size = CGSize(width: (textSize.width + padding * 2).rounded(.up),
                      height: (textSize.height + padding * 0.8).rounded(.up))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = false
    format.preferredRange = .standard
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
        if isPill {
            context.cgContext.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: size),
                                             cornerWidth: size.height / 2,
                                             cornerHeight: size.height / 2,
                                             transform: nil))
            context.cgContext.setFillColor(edge.cgColor(alpha: 0.85))
            context.cgContext.fillPath()
        }
        note.draw(at: CGPoint(x: padding, y: padding * 0.4))
    }.cgImage
}
