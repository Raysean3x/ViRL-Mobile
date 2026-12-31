import SwiftUI

private let pictureWidth = 1440.0
private let peakPictureInterval: ContinuousClock.Duration = .seconds(180)

private func recapPicturesDirectory() -> URL {
    createAndGetDirectory(name: "RecapPictures")
}

private func recapPictureUrl(id: UUID) -> URL {
    recapPicturesDirectory().appending(component: "\(id.uuidString).jpg")
}

private func shrink(image: UIImage) -> Data? {
    let scale = min(pictureWidth / max(image.size.width, 1), 1)
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
    }
}

extension Model {
    func recapPicture(recap: LiveRecap) -> UIImage? {
        UIImage(contentsOfFile: recapPictureUrl(id: recap.id).path())
    }

    func takeRecapPicture(isMoment: Bool) {
        guard let id = virlRecap.tracker.current?.id, !virlState.hidden, !calls.isBlurring else {
            return
        }
        if !isMoment {
            guard virlRecap.momentPictureId != id else {
                return
            }
            if let pictureTime = virlRecap.pictureTime, pictureTime.duration(to: .now) < peakPictureInterval {
                return
            }
        }
        virlRecap.pictureTime = .now
        media.takeSnapshot(age: 0) { image, _, _ in
            guard !self.virlState.hidden, !self.calls.isBlurring else {
                return
            }
            if isMoment {
                self.virlRecap.momentPictureId = id
            }
            DispatchQueue.global(qos: .utility).async {
                try? shrink(image: image)?.write(to: recapPictureUrl(id: id))
            }
        }
    }

    func removeOldRecapPictures() {
        let names = Set(virlRecap.recaps.map { "\($0.id.uuidString).jpg" })
        let current = virlRecap.tracker.current.map { "\($0.id.uuidString).jpg" }
        let urls = try? FileManager.default.contentsOfDirectory(at: recapPicturesDirectory(),
                                                                includingPropertiesForKeys: nil)
        for url in urls ?? []
            where !names.contains(url.lastPathComponent) && url.lastPathComponent != current
        {
            url.remove()
        }
    }
}
