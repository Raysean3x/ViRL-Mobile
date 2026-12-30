import QuartzCore
import SwiftUI

struct AudioMeterSmoother {
    private(set) var value: Double = 0

    mutating func update(level: Float, seconds: Double) -> Double {
        let target = level.isFinite ? ((Double(level) + 60) / 60).clamped(to: 0 ... 1) : 0
        let time = target > value ? 0.03 : 0.22
        value += (target - value) * (1 - exp(-seconds / time))
        return value
    }
}

class LevelUIView: UIView {
    private var displayLink: CADisplayLink?
    private var latestTime: CFTimeInterval?
    var getLevel: (() -> Float)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        displayLink?.invalidate()
        displayLink = nil
        latestTime = nil
        guard window != nil else {
            return
        }
        let displayLink = CADisplayLink(target: self, selector: #selector(tick))
        displayLink.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        displayLink.add(to: .main, forMode: .common)
        self.displayLink = displayLink
    }

    func update(level _: Float, time _: Double, seconds _: Double) {}

    @objc private func tick(displayLink: CADisplayLink) {
        let seconds = latestTime.map { displayLink.timestamp - $0 } ?? 0
        latestTime = displayLink.timestamp
        update(level: getLevel?() ?? -.infinity, time: displayLink.timestamp, seconds: min(seconds, 0.2))
    }
}

final class MeterUIView: LevelUIView {
    private let bar = CALayer()
    private var smoother = AudioMeterSmoother()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(VirlTheme.line)
        clipsToBounds = true
        bar.anchorPoint = .zero
        bar.actions = ["bounds": NSNull(), "position": NSNull(), "backgroundColor": NSNull()]
        layer.addSublayer(bar)
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }

    override func update(level: Float, time _: Double, seconds: Double) {
        let value = smoother.update(level: level, seconds: seconds)
        bar.frame = CGRect(x: 0, y: 0, width: bounds.width * value, height: bounds.height)
        let color = value > 0.92 ? VirlTheme.bad : value > 0.8 ? Color.yellow : VirlTheme.good
        bar.backgroundColor = UIColor(color).cgColor
    }
}

final class MicRingUIView: LevelUIView {
    private var ring = MicRingLevel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        layer.cornerRadius = VirlTheme.corner
        layer.borderWidth = 3
        layer.borderColor = UIColor(VirlTheme.line).cgColor
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func update(level: Float, time: Double, seconds: Double) {
        let color = if let hue = ring.hue(level: level, time: time, seconds: seconds) {
            UIColor(hue: hue, saturation: 0.85, brightness: 1, alpha: 1)
        } else {
            UIColor(VirlTheme.line)
        }
        layer.borderColor = color.cgColor
    }
}

struct VirlMicRingView: UIViewRepresentable {
    let getLevel: () -> Float

    func makeUIView(context _: Context) -> MicRingUIView {
        let view = MicRingUIView()
        view.getLevel = getLevel
        return view
    }

    func updateUIView(_: MicRingUIView, context _: Context) {}
}

struct VirlMeterView: UIViewRepresentable {
    let getLevel: () -> Float

    func makeUIView(context _: Context) -> MeterUIView {
        let view = MeterUIView()
        view.getLevel = getLevel
        return view
    }

    func updateUIView(_: MeterUIView, context _: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, uiView _: MeterUIView, context _: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 60, height: 4)
    }
}
