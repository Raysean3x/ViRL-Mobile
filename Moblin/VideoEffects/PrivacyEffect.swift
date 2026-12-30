import CoreImage
import MetalPetal
import simd

private func privacyScale(size: CGSize) -> Float {
    max(Float(size.maximum()) / 14, 8)
}

final class PrivacyEffect: VideoEffect, @unchecked Sendable {
    private let filter = CIFilter.pixellate()
    private let blur = CIFilter.gaussianBlur()
    private let filterMetalPetal = MTIPixellateFilter()
    private let blurMetalPetal = MTIMPSGaussianBlurFilter()

    override func execute(_ image: CIImage, _: VideoEffectInfo) -> CIImage {
        let scale = privacyScale(size: image.extent.size)
        filter.inputImage = image.clampedToExtent()
        filter.center = .zero
        filter.scale = scale
        blur.inputImage = filter.outputImage
        blur.radius = scale / 3
        return blur.outputImage?.cropped(to: image.extent) ?? CIImage.black.cropped(to: image.extent)
    }

    override func executeMetalPetal(_ image: MTIImage, _: VideoEffectInfo) -> MTIImage {
        let scale = privacyScale(size: image.extent.size)
        filterMetalPetal.inputImage = image
        filterMetalPetal.scale = .init(scale, scale)
        guard let pixellated = filterMetalPetal.outputImage else {
            return MTIImage(color: .black, sRGB: false, size: image.extent.size)
        }
        blurMetalPetal.inputImage = pixellated
        blurMetalPetal.radius = scale / 3
        return blurMetalPetal.outputImage ?? pixellated
    }
}
