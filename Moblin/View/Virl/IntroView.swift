import AVFoundation
import SwiftUI

private let introTimeout = 5.0
private let flySeconds = 0.7
private let lastIntroKey = "virlLastIntro"

private func nextIntro() -> IntroChoice {
    let last = UserDefaults.standard.string(forKey: lastIntroKey).flatMap { IntroChoice(rawValue: $0) }
    let intro = IntroChoice.pick(last: last)
    UserDefaults.standard.set(intro.rawValue, forKey: lastIntroKey)
    return intro
}

private struct LogoShape: Shape {
    var zoom: Double
    let isHole: Bool

    var animatableData: Double {
        get {
            zoom
        }
        set {
            zoom = newValue
        }
    }

    func path(in rect: CGRect) -> Path {
        let logo = IntroLogo(width: rect.width, height: rect.height)
        return Path { path in
            if isHole {
                path.addRect(rect)
            }
            path.addLines(logo.points(zoom: zoom))
            path.closeSubpath()
            path.addEllipse(in: logo.dot(zoom: zoom))
        }
    }
}

private struct IntroFrames: @unchecked Sendable {
    let samples: [CMSampleBuffer]
    let end: CMTime
}

private func readFrames(asset: AVURLAsset, track: AVAssetTrack) -> IntroFrames? {
    guard let reader = try? AVAssetReader(asset: asset) else {
        return nil
    }
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
    guard reader.canAdd(output) else {
        return nil
    }
    reader.add(output)
    guard reader.startReading() else {
        return nil
    }
    var samples: [CMSampleBuffer] = []
    var end = CMTime.zero
    while let sample = output.copyNextSampleBuffer() {
        guard sample.numSamples > 0, sample.presentationTimeStamp.isNumeric else {
            continue
        }
        samples.append(sample)
        end = max(end, sample.presentationTimeStamp)
    }
    return samples.isEmpty ? nil : IntroFrames(samples: samples, end: end)
}

private func loadFrames(url: URL, onLoaded: @escaping @MainActor @Sendable (IntroFrames?) -> Void) {
    let asset = AVURLAsset(url: url)
    asset.loadTracks(withMediaType: .video) { tracks, _ in
        let frames = tracks?.first.flatMap { readFrames(asset: asset, track: $0) }
        DispatchQueue.main.async {
            onLoaded(frames)
        }
    }
}

private func hide(sample: CMSampleBuffer) {
    guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
          CFArrayGetCount(attachments) > 0
    else {
        return
    }
    let dictionary = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
    CFDictionarySetValue(dictionary,
                         Unmanaged.passUnretained(kCMSampleAttachmentKey_DoNotDisplay).toOpaque(),
                         Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
}

private final class IntroPlayerView: UIView {
    override static var layerClass: AnyClass {
        AVSampleBufferDisplayLayer.self
    }

    private let intro: IntroChoice
    private let onEnd: @MainActor (Bool) -> Void
    private var isPortrait: Bool?
    private var timebase: CMTimebase?
    private var endTask: Task<Void, Never>?
    private var samples: [CMSampleBuffer] = []
    private var loadId = 0

    init(intro: IntroChoice, onEnd: @escaping @MainActor (Bool) -> Void) {
        self.intro = intro
        self.onEnd = onEnd
        super.init(frame: .zero)
        displayLayer()?.videoGravity = .resizeAspectFill
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    private func displayLayer() -> AVSampleBufferDisplayLayer? {
        layer as? AVSampleBufferDisplayLayer
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else {
            return
        }
        let isPortrait = bounds.height > bounds.width
        guard isPortrait != self.isPortrait else {
            return
        }
        self.isPortrait = isPortrait
        guard let url = Bundle.main.url(forResource: intro.fileName(isPortrait: isPortrait),
                                        withExtension: "mp4")
        else {
            onEnd(false)
            return
        }
        loadId += 1
        let id = loadId
        loadFrames(url: url) { [weak self] frames in
            guard let self, id == loadId else {
                return
            }
            play(frames: frames)
        }
    }

    private func play(frames: IntroFrames?) {
        guard let frames,
              let displayLayer = displayLayer(),
              let timebase = try? CMTimebase(sourceClock: CMClockGetHostTimeClock())
        else {
            onEnd(false)
            return
        }
        let start = self.timebase?.time ?? CMTime(value: -3, timescale: 60)
        self.timebase = timebase
        displayLayer.stopRequestingMediaData()
        displayLayer.flush()
        displayLayer.controlTimebase = timebase
        for sample in frames.samples where sample.presentationTimeStamp < start {
            hide(sample: sample)
        }
        samples = frames.samples
        feed()
        try? timebase.setTime(start)
        try? timebase.setRate(1)
        endTask?.cancel()
        let left = max((frames.end - start).seconds, 0)
        endTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000))
            guard !Task.isCancelled else {
                return
            }
            self?.onEnd(true)
        }
    }

    private func feed() {
        displayLayer()?.requestMediaDataWhenReady(on: .main) { [weak self] in
            MainActor.assumeIsolated {
                self?.feedReady()
            }
        }
    }

    private func feedReady() {
        guard let displayLayer = displayLayer() else {
            return
        }
        while displayLayer.isReadyForMoreMediaData {
            guard !samples.isEmpty else {
                displayLayer.stopRequestingMediaData()
                return
            }
            displayLayer.enqueue(samples.removeFirst())
        }
    }

    func stop() {
        loadId += 1
        endTask?.cancel()
        displayLayer()?.stopRequestingMediaData()
        displayLayer()?.flushAndRemoveImage()
    }
}

private struct IntroPlayerRepresentable: UIViewRepresentable {
    let intro: IntroChoice
    let onEnd: @MainActor (Bool) -> Void

    func makeUIView(context _: Context) -> IntroPlayerView {
        IntroPlayerView(intro: intro, onEnd: onEnd)
    }

    func updateUIView(_: IntroPlayerView, context _: Context) {}

    static func dismantleUIView(_ view: IntroPlayerView, coordinator _: ()) {
        view.stop()
    }
}

struct IntroView: View {
    @Binding var presenting: Bool
    @State private var intro = nextIntro()
    @State private var zoom = 1.0
    @State private var logoOpacity = 1.0
    @State private var opacity = 1.0
    @State private var isFlying = false

    private func close() {
        guard presenting else {
            return
        }
        withAnimation(.easeOut(duration: 0.25)) {
            presenting = false
        }
    }

    private func fly() async {
        guard !isFlying else {
            return
        }
        isFlying = true
        withAnimation(.easeOut(duration: 0.1)) {
            logoOpacity = 0
        }
        withAnimation(.timingCurve(0.55, 0.055, 0.675, 0.19, duration: flySeconds)) {
            zoom = IntroLogo.wholeZoom
        }
        withAnimation(.easeOut(duration: 0.2).delay(flySeconds - 0.25)) {
            opacity = 0
        }
        try? await Task.sleep(nanoseconds: UInt64(flySeconds * 1_000_000_000))
        presenting = false
    }

    private func videoEnded(isPlayed: Bool) {
        guard isPlayed else {
            Task {
                close()
            }
            return
        }
        Task {
            await fly()
        }
    }

    private func edge(width: CGFloat, opacity: Double) -> some View {
        LogoShape(zoom: zoom, isHole: false)
            .stroke(VirlTheme.accent.opacity(opacity * (1 - logoOpacity)), lineWidth: width)
    }

    private func video(size: CGSize) -> some View {
        let logo = IntroLogo(width: size.width, height: size.height)
        return ZStack {
            Color.black
            IntroPlayerRepresentable(intro: intro, onEnd: videoEnded)
                .scaleEffect(zoom, anchor: UnitPoint(x: 0.5, y: logo.anchorY() / max(size.height, 1)))
        }
        .mask {
            ZStack {
                LogoShape(zoom: zoom, isHole: true)
                    .fill(.black, style: FillStyle(eoFill: true))
                LogoShape(zoom: zoom, isHole: false)
                    .fill(.black)
                    .opacity(logoOpacity)
            }
        }
    }

    var body: some View {
        GeometryReader { metrics in
            ZStack {
                video(size: metrics.size)
                edge(width: 12, opacity: 0.18)
                edge(width: 5, opacity: 0.35)
                edge(width: 1.5, opacity: 0.9)
            }
        }
        .opacity(opacity)
        .contentShape(Rectangle())
        .onTapGesture {
            close()
        }
        .task {
            try? await Task.sleep(nanoseconds: UInt64(introTimeout * 1_000_000_000))
            if !isFlying {
                close()
            }
        }
        .accessibilityHidden(true)
    }
}
