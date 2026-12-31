import Photos
import SwiftUI

private let clipsStorage = SimpleStringStorage(key: "virlClips")
private let afterMarkNanoseconds: UInt64 = 3_000_000_000
private let afterStreamNanoseconds: UInt64 = 6_000_000_000
private let maximumClips = 60
private let maximumFailures = 3
private let freeSpaceNeeded: Int64 = 1_000_000_000

struct VirlClip: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var recapId: UUID?
    var isReady = false
    var failures = 0

    private static func directory() -> URL {
        createAndGetDirectory(name: "Clips")
    }

    func url() -> URL {
        Self.directory().appending(component: "ViRL clip \(id.uuidString.prefix(8)).mp4")
    }

    func rawUrl() -> URL {
        Self.directory().appending(component: "\(id.uuidString).raw.mp4")
    }

    func hasFailed() -> Bool {
        !isReady && failures >= maximumFailures
    }
}

@MainActor
class VirlClips: ObservableObject {
    @Published var clips: [VirlClip] = []
    @Published var isMaking = false
    @Published var presenting = false
    var isBuffering = false
}

extension Model {
    func loadVirlClips() {
        if let clips = try? JSONDecoder().decode([VirlClip].self, from: Data(clipsStorage.get().utf8)) {
            virlClips.clips = clips
        }
        makeClipsLater()
    }

    func isReplayWanted() -> Bool {
        stream.replay.enabled || virlClips.isBuffering
    }

    func updateClipBuffering() {
        let isBuffering = database.virl.clips && isLive && !virlState.hot
        guard isBuffering != virlClips.isBuffering else {
            return
        }
        virlClips.isBuffering = isBuffering
        if !stream.replay.enabled {
            updateReplayBuffering()
        }
    }

    func virlClipsLiveChanged() {
        updateClipBuffering()
        if !isLive {
            makeClipsLater()
        }
    }

    func setVirlClips(on: Bool) {
        database.virl.clips = on
        if on, database.virl.clipsToPhotos {
            checkPhotoLibraryAuthorization()
        }
        updateClipBuffering()
    }

    func saveMomentClip() {
        guard database.virl.clips, isLive, virlClips.isBuffering, !virlState.hidden else {
            return
        }
        guard hasSpaceForClips() else {
            makeWarningToast(title: String(localized: "No clip saved"),
                             subTitle: String(localized: "Your phone is almost full."))
            return
        }
        let clip = VirlClip(recapId: virlRecap.tracker.current?.id)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: afterMarkNanoseconds)
            guard !virlState.hidden else {
                return
            }
            replayBuffer.createFile { file in
                DispatchQueue.main.async {
                    self.addClip(clip: clip, file: file)
                }
            }
        }
    }

    func deleteClip(clip: VirlClip) {
        clip.url().remove()
        clip.rawUrl().remove()
        withAnimation(.virlOpen) {
            virlClips.clips.removeAll { $0.id == clip.id }
        }
        storeClips()
    }

    func saveClipToPhotos(clip: VirlClip, quiet: Bool = false) {
        let url = clip.url()
        PHPhotoLibrary.shared().performChanges { @Sendable in
            PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
        } completionHandler: { @Sendable isSaved, _ in
            DispatchQueue.main.async {
                if isSaved {
                    if !quiet {
                        self.makeToast(title: String(localized: "Clip saved to Photos"))
                    }
                } else {
                    self.makeErrorToast(title: String(localized: "Couldn't save the clip to Photos"))
                }
            }
        }
    }

    func makeClips() {
        guard !isLive, isAppActive, !virlClips.isMaking, let clip = nextClip() else {
            return
        }
        virlClips.isMaking = true
        Task { @MainActor in
            var numberOfReady = 0
            var next: VirlClip? = clip
            while let clip = next {
                if await makeClip(clip: clip) {
                    numberOfReady += 1
                }
                next = isLive || !isAppActive ? nil : nextClip()
            }
            virlClips.isMaking = false
            if numberOfReady > 0 {
                showClipsReady(count: numberOfReady)
            }
        }
    }

    private func nextClip() -> VirlClip? {
        virlClips.clips.last { !$0.isReady && !$0.hasFailed() }
    }

    private func makeClip(clip: VirlClip) async -> Bool {
        var clip = clip
        let shape = clip.failures + 1 == maximumFailures ? .stream : database.virl.clipShape
        do {
            try await exportClip(source: clip.rawUrl(), destination: clip.url(), shape: shape)
            clip.isReady = true
            clip.rawUrl().remove()
        } catch {
            logger.info("clips: Failed to make a clip: \(error)")
            if isAppActive {
                clip.failures += 1
            }
        }
        guard let index = virlClips.clips.firstIndex(where: { $0.id == clip.id }) else {
            clip.url().remove()
            return false
        }
        virlClips.clips[index] = clip
        storeClips()
        if clip.isReady, database.virl.clipsToPhotos {
            saveClipToPhotos(clip: clip, quiet: true)
        }
        return clip.isReady
    }

    private func makeClipsLater() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: afterStreamNanoseconds)
            makeClips()
        }
    }

    private func showClipsReady(count: Int) {
        makeToast(title: count == 1
            ? String(localized: "Your clip is ready")
            : String(localized: "\(count) clips are ready"),
            subTitle: String(localized: "Tap to see them."))
        {
            self.virlClips.presenting = true
        }
    }

    private func addClip(clip: VirlClip, file: ReplayBufferFile?) {
        guard let file, (try? FileManager.default.copyItem(at: file.url, to: clip.rawUrl())) != nil else {
            makeErrorToast(title: String(localized: "Couldn't save that clip"))
            return
        }
        virlClips.clips.insert(clip, at: 0)
        while virlClips.clips.count > maximumClips {
            let old = virlClips.clips.removeLast()
            old.url().remove()
            old.rawUrl().remove()
        }
        storeClips()
        makeClipsLater()
    }

    private func hasSpaceForClips() -> Bool {
        let values = try? URL.documentsDirectory
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return (values?.volumeAvailableCapacityForImportantUsage ?? .max) > freeSpaceNeeded
    }

    private func storeClips() {
        if let data = try? JSONEncoder().encode(virlClips.clips) {
            clipsStorage.set(String.fromUtf8(data: data))
        }
    }
}
