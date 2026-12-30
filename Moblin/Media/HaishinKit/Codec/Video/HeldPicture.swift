import CoreImage
import UIKit

private func makeNote(text: String, videoSize: CGSize) -> CIImage? {
    let shortSide = min(videoSize.width, videoSize.height)
    let font = UIFont.systemFont(ofSize: shortSide * 0.036, weight: .semibold)
    let note = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.white])
    let textSize = note.size()
    let size = CGSize(width: (textSize.width + font.pointSize * 1.8).rounded(.up),
                      height: (textSize.height + font.pointSize * 0.9).rounded(.up))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
        context.cgContext.setFillColor(CGColor(gray: 0, alpha: 0.7))
        context.cgContext.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: size),
                                         cornerWidth: size.height / 2,
                                         cornerHeight: size.height / 2,
                                         transform: nil))
        context.cgContext.fillPath()
        note.draw(at: CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2))
    }
    return CIImage(image: image)?.transformed(by: CGAffineTransform(
        translationX: (videoSize.width - size.width) / 2,
        y: videoSize.height - size.height - shortSide * 0.06
    ))
}

func makeHeldPicture(imageBuffer: CVImageBuffer, text: String) -> CVImageBuffer? {
    let attributes: [NSString: AnyObject] = [
        kCVPixelBufferIOSurfacePropertiesKey: NSDictionary(),
        kCVPixelBufferMetalCompatibilityKey: kCFBooleanTrue,
    ]
    var output: CVPixelBuffer?
    let width = CVPixelBufferGetWidth(imageBuffer)
    let height = CVPixelBufferGetHeight(imageBuffer)
    CVPixelBufferCreate(kCFAllocatorDefault,
                        width,
                        height,
                        CVPixelBufferGetPixelFormatType(imageBuffer),
                        attributes as CFDictionary?,
                        &output)
    guard let output else {
        return nil
    }
    CVBufferPropagateAttachments(imageBuffer, output)
    let picture = CIImage(cvPixelBuffer: imageBuffer)
    let size = CGSize(width: width, height: height)
    let image = makeNote(text: text, videoSize: size)?.composited(over: picture) ?? picture
    CIContext().render(image,
                       to: output,
                       bounds: CGRect(origin: .zero, size: size),
                       colorSpace: picture.colorSpace)
    return output
}
