@preconcurrency import AVFoundation
import CoreImage
import Vision

private let clipSeconds = 22.0
private let lookInterval = 0.5
private let tallSize = CGSize(width: 1080, height: 1920)
private let lookSize = CGSize(width: 640, height: 640)

enum ClipMakerError: Error {
    case noVideo
    case failed
}

private struct TallFrame {
    let framing: ClipFraming?

    func make(image: CIImage, time: Double) -> CIImage {
        let extent = image.extent
        let image = image.transformed(by: .init(translationX: -extent.minX, y: -extent.minY))
        if let framing {
            return follow(image: image, size: extent.size, center: framing.center(at: time))
        }
        return wide(image: image, size: extent.size)
    }

    private func follow(image: CIImage, size: CGSize, center: Double) -> CIImage {
        let width = size.height * tallSize.width / tallSize.height
        let middle = CGFloat(center) * size.width
        let x = min(max(middle - width / 2, 0), size.width - width)
        return cut(image: image, rect: CGRect(x: x, y: 0, width: width, height: size.height),
                   scale: tallSize.height / size.height)
    }

    private func wide(image: CIImage, size: CGSize) -> CIImage {
        let width = min(size.height * 0.9, size.width)
        let scale = tallSize.width / width
        let front = cut(image: image,
                        rect: CGRect(x: (size.width - width) / 2, y: 0, width: width, height: size.height),
                        scale: scale)
        let height = size.height * scale
        let back = follow(image: image, size: size, center: 0.5)
            .clampedToExtent()
            .applyingGaussianBlur(sigma: 45)
            .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: -0.12])
            .cropped(to: CGRect(origin: .zero, size: tallSize))
        return front
            .transformed(by: .init(translationX: 0, y: (tallSize.height - height) / 2))
            .composited(over: back)
            .cropped(to: CGRect(origin: .zero, size: tallSize))
    }

    private func cut(image: CIImage, rect: CGRect, scale: Double) -> CIImage {
        image
            .cropped(to: rect)
            .transformed(by: .init(translationX: -rect.minX, y: -rect.minY))
            .transformed(by: .init(scaleX: scale, y: scale))
    }
}

private func findSubjects(image: CGImage) -> [ClipSubject] {
    let faces = VNDetectFaceRectanglesRequest()
    let people = VNDetectHumanRectanglesRequest()
    try? VNImageRequestHandler(cgImage: image).perform([faces, people])
    let boxes: [CGRect] = if let results = faces.results, !results.isEmpty {
        results.map(\.boundingBox)
    } else {
        (people.results ?? []).map(\.boundingBox)
    }
    return boxes.map { ClipSubject(center: $0.midX, size: $0.width * $0.height) }
}

private func findFraming(asset: AVURLAsset, start: Double, end: Double) async -> ClipFraming? {
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = lookSize
    generator.requestedTimeToleranceBefore = CMTime(seconds: 0.2)
    generator.requestedTimeToleranceAfter = CMTime(seconds: 0.2)
    var samples: [(time: Double, subjects: [ClipSubject])] = []
    for time in stride(from: start, to: end, by: lookInterval) {
        guard let image = try? await generator.image(at: CMTime(seconds: time)).image else {
            continue
        }
        samples.append((time, findSubjects(image: image)))
    }
    return ClipFraming(samples: samples)
}

func exportClip(source: URL, destination: URL, shape: SettingsVirlClipShape) async throws {
    let asset = AVURLAsset(url: source)
    guard let track = try await asset.loadTracks(withMediaType: .video).first else {
        throw ClipMakerError.noVideo
    }
    let (naturalSize, transform) = try await track.load(.naturalSize, .preferredTransform)
    let size = naturalSize.applying(transform)
    let duration = try await asset.load(.duration)
    let start = max(duration.seconds - clipSeconds, 0)
    let isTall = shape == .tall && abs(size.width) > abs(size.height)
    let preset = isTall ? AVAssetExportPresetHighestQuality : AVAssetExportPresetPassthrough
    guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
        throw ClipMakerError.failed
    }
    if isTall {
        let framing = await findFraming(asset: asset, start: start, end: duration.seconds)
        let frame = TallFrame(framing: framing)
        let composition = try await AVMutableVideoComposition.videoComposition(
            with: asset,
            applyingCIFiltersWithHandler: { request in
                request.finish(with: frame.make(image: request.sourceImage,
                                                time: request.compositionTime.seconds),
                               context: nil)
            }
        )
        composition.renderSize = tallSize
        session.videoComposition = composition
    }
    destination.remove()
    session.timeRange = CMTimeRange(start: CMTime(seconds: start), end: duration)
    session.outputURL = destination
    session.outputFileType = .mp4
    session.shouldOptimizeForNetworkUse = true
    await session.export()
    guard session.status == .completed else {
        destination.remove()
        throw session.error ?? ClipMakerError.failed
    }
}
