import AVKit
import Foundation

extension Model {
    func setupPictureInPicture() {
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            return
        }
        let contentSource = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: streamPreviewView.layer,
            playbackDelegate: self
        )
        let controller = AVPictureInPictureController(contentSource: contentSource)
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.delegate = self
        pipController = controller
        updatePictureInPicture()
    }

    func updatePictureInPicture() {
        if isMiniWindowWanted() {
            if pipController?.contentSource == nil {
                pipController?.contentSource = AVPictureInPictureController.ContentSource(
                    sampleBufferDisplayLayer: streamPreviewView.layer,
                    playbackDelegate: self
                )
            }
        } else {
            pipController?.contentSource = nil
        }
    }

    func closePictureInPictureIfActive() {
        guard isAppActive, pipController?.isPictureInPictureActive == true else {
            return
        }
        pipController?.stopPictureInPicture()
    }

    func pictureInPictureEnabled() -> Bool {
        pipController?.contentSource != nil
    }
}

extension Model: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.closePictureInPictureIfActive()
        }
    }

    nonisolated func pictureInPictureController(
        _: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool)
            -> Void
    ) {
        completionHandler(true)
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.stopIdleMiniWindowIfClosed()
        }
    }
}

extension Model: AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureController(
        _: AVPictureInPictureController,
        setPlaying _: Bool
    ) {}

    nonisolated func pictureInPictureControllerTimeRangeForPlayback(
        _: AVPictureInPictureController
    ) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    nonisolated func pictureInPictureControllerIsPlaybackPaused(
        _: AVPictureInPictureController
    ) -> Bool {
        false
    }

    nonisolated func pictureInPictureController(
        _: AVPictureInPictureController,
        didTransitionToRenderSize _: CMVideoDimensions
    ) {}

    nonisolated func pictureInPictureController(
        _: AVPictureInPictureController,
        skipByInterval _: CMTime,
        completion completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }
}
