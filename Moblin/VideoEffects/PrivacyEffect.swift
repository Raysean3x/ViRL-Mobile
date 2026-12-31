import CoreImage
import MetalPetal
import simd

private let shrink = 4.0

private func blurRadius(size: CGSize) -> Float {
    max(Float(size.maximum()) / 24, 8)
}

final class PrivacyEffect: VideoEffect, @unchecked Sendable {
    private let blur = CIFilter.gaussianBlur()
    private let blurMetalPetal = MTIMPSGaussianBlurFilter()

    override func execute(_ image: CIImage, _: VideoEffectInfo) -> CIImage {
        blur.inputImage = image.clampedToExtent()
        blur.radius = blurRadius(size: image.extent.size)
        return blur.outputImage?.cropped(to: image.extent) ?? CIImage.black.cropped(to: image.extent)
    }

    override func executeMetalPetal(_ image: MTIImage, _: VideoEffectInfo) -> MTIImage {
        let size = image.extent.size
        let smallSize = CGSize(width: max((size.width / shrink).rounded(), 1),
                               height: max((size.height / shrink).rounded(), 1))
        blurMetalPetal.inputImage = image.resized(to: smallSize)
        blurMetalPetal.radius = blurRadius(size: smallSize)
        return blurMetalPetal.outputImage?.resized(to: size)
            ?? MTIImage(color: .black, sRGB: false, size: size)
    }
}
