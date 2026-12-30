import CoreImage
import MetalPetal
import simd

private func encoded(_ value: Double) -> Float {
    Float(pow(value, 1 / 2.2))
}

final class SteadyColorsEffect: VideoEffect, @unchecked Sendable {
    private var colors = SteadyColors()
    private let filter = CIFilter.colorMatrix()
    private let filterMetalPetal = MTIColorMatrixFilter()

    func add(red: Double, green: Double, blue: Double, time: Double) {
        processorPipelineQueue.async {
            self.colors.add(red: red, green: green, blue: blue, time: time)
        }
    }

    func lensChanged(time: Double) {
        processorPipelineQueue.async {
            self.colors.lensChanged(time: time)
        }
    }

    func reset() {
        processorPipelineQueue.async {
            self.colors.reset()
        }
    }

    override func execute(_ image: CIImage, _ info: VideoEffectInfo) -> CIImage {
        guard let correction = colors.update(time: info.presentationTimeStamp.seconds) else {
            return image
        }
        filter.inputImage = image
        filter.rVector = CIVector(x: correction.red, y: 0, z: 0, w: 0)
        filter.gVector = CIVector(x: 0, y: correction.green, z: 0, w: 0)
        filter.bVector = CIVector(x: 0, y: 0, z: correction.blue, w: 0)
        return filter.outputImage ?? image
    }

    override func executeMetalPetal(_ image: MTIImage, _ info: VideoEffectInfo) -> MTIImage {
        guard let correction = colors.update(time: info.presentationTimeStamp.seconds) else {
            return image
        }
        filterMetalPetal.inputImage = image
        filterMetalPetal.colorMatrix = MTIColorMatrix(
            matrix: simd_float4x4(diagonal: SIMD4<Float>(encoded(correction.red),
                                                         encoded(correction.green),
                                                         encoded(correction.blue),
                                                         1)),
            bias: SIMD4<Float>(0, 0, 0, 0)
        )
        return filterMetalPetal.outputImage ?? image
    }
}
