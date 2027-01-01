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

private final class IntroPlayerView: UIView {
    override static var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    private let player = AVPlayer()
    private let intro: IntroChoice
    private var isPortrait: Bool?

    init(intro: IntroChoice) {
        self.intro = intro
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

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
        guard let url = Bundle.main.url(forResource: intro.fileName(isPortrait: isPortrait),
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
    let intro: IntroChoice

    func makeUIView(context _: Context) -> IntroPlayerView {
        let view = IntroPlayerView(intro: intro)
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

    private func edge(width: CGFloat, opacity: Double) -> some View {
        LogoShape(zoom: zoom, isHole: false)
            .stroke(VirlTheme.accent.opacity(opacity * (1 - logoOpacity)), lineWidth: width)
    }

    private func video(size: CGSize) -> some View {
        let logo = IntroLogo(width: size.width, height: size.height)
        return ZStack {
            Color.black
            IntroPlayerRepresentable(intro: intro)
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
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)
            .receive(on: DispatchQueue.main))
        { _ in
            Task {
                await fly()
            }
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
