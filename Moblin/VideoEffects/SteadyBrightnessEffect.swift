import AVFoundation
import CoreImage
import ImageIO
import MetalPetal
import simd

private func number(_ value: Any?) -> Double? {
    (value as? NSNumber)?.doubleValue ?? ((value as? [Any])?.first as? NSNumber)?.doubleValue
}

final class SteadyBrightnessEffect: VideoEffect, @unchecked Sendable {
    private var brightness = SteadyBrightness()
    private var device: AVCaptureDevice?
    private let filter = CIFilter.colorMatrix()
    private let filterMetalPetal = MTIColorMatrixFilter()

    func setDevice(device: AVCaptureDevice?) {
        processorPipelineQueue.async {
            self.device = device
            self.brightness.reset()
        }
    }

    override func handleCameraFrame(_ device: AVCaptureDevice, _ sampleBuffer: CMSampleBuffer) {
        guard device == self.device else {
            return
        }
        let exif = CMGetAttachment(sampleBuffer,
                                   key: kCGImagePropertyExifDictionary,
                                   attachmentModeOut: nil) as? [String: Any]
        guard let iso = number(exif?[kCGImagePropertyExifISOSpeedRatings as String]),
              let exposure = number(exif?[kCGImagePropertyExifExposureTime as String])
        else {
            return
        }
        brightness.add(iso: iso,
                       exposure: exposure,
                       aperture: number(exif?[kCGImagePropertyExifFNumber as String])
                           ?? Double(device.lensAperture),
                       bias: Double(device.exposureTargetBias),
                       offset: Double(device.exposureTargetOffset),
                       time: sampleBuffer.presentationTimeStamp.seconds)
    }

    override func execute(_ image: CIImage, _: VideoEffectInfo) -> CIImage {
        guard let gain = brightness.gain() else {
            return image
        }
        filter.inputImage = image
        filter.rVector = CIVector(x: gain, y: 0, z: 0, w: 0)
        filter.gVector = CIVector(x: 0, y: gain, z: 0, w: 0)
        filter.bVector = CIVector(x: 0, y: 0, z: gain, w: 0)
        return filter.outputImage ?? image
    }

    override func executeMetalPetal(_ image: MTIImage, _: VideoEffectInfo) -> MTIImage {
        guard let gain = brightness.gain() else {
            return image
        }
        let encodedGain = Float(pow(gain, 1 / 2.2))
        filterMetalPetal.inputImage = image
        filterMetalPetal.colorMatrix = MTIColorMatrix(
            matrix: simd_float4x4(diagonal: SIMD4<Float>(encodedGain, encodedGain, encodedGain, 1)),
            bias: SIMD4<Float>(0, 0, 0, 0)
        )
        return filterMetalPetal.outputImage ?? image
    }
}
