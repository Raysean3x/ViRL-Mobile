import AVFoundation
import SwiftUI

private let introTimeout = 4.0

private final class IntroPlayerView: UIView {
    override static var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    private let player = AVPlayer()
    private var isPortrait: Bool?

    func setup() {
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.actionAtItemEnd = .pause
        guard let playerLayer = layer as? AVPlayerLayer else {
            return
        }
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspectFill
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
        guard let url = Bundle.main.url(forResource: isPortrait ? "IntroPortrait" : "IntroLandscape",
                                        withExtension: "mp4")
        else {
            return
        }
        let time = player.currentTime()
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        if time.isNumeric, time > .zero {
            player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
    }
}

private struct IntroPlayerRepresentable: UIViewRepresentable {
    func makeUIView(context _: Context) -> IntroPlayerView {
        let view = IntroPlayerView()
        view.setup()
        return view
    }

    func updateUIView(_: IntroPlayerView, context _: Context) {}

    static func dismantleUIView(_ view: IntroPlayerView, coordinator _: ()) {
        view.stop()
    }
}

struct IntroView: View {
    @Binding var presenting: Bool

    private func finish() {
        guard presenting else {
            return
        }
        withAnimation(.easeOut(duration: 0.35)) {
            presenting = false
        }
    }

    var body: some View {
        ZStack {
            Color(red: 0.020, green: 0.024, blue: 0.047)
            IntroPlayerRepresentable()
        }
        .contentShape(Rectangle())
        .onTapGesture {
            finish()
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)
            .receive(on: DispatchQueue.main))
        { _ in
            finish()
        }
        .task {
            try? await Task.sleep(nanoseconds: UInt64(introTimeout * 1_000_000_000))
            finish()
        }
        .accessibilityHidden(true)
    }
}
