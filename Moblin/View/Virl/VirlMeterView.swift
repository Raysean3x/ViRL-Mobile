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

final class MeterUIView: UIView {
    private let bar = CALayer()
    private var displayLink: CADisplayLink?
    private var smoother = AudioMeterSmoother()
    private var latestTime: CFTimeInterval?
    var getLevel: (() -> Float)?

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

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }

    @objc private func tick(displayLink: CADisplayLink) {
        let seconds = latestTime.map { displayLink.timestamp - $0 } ?? 0
        latestTime = displayLink.timestamp
        let level = getLevel?() ?? -.infinity
        let value = smoother.update(level: level, seconds: min(seconds, 0.2))
        bar.frame = CGRect(x: 0, y: 0, width: bounds.width * value, height: bounds.height)
        let color = value > 0.92 ? VirlTheme.bad : value > 0.8 ? Color.yellow : VirlTheme.good
        bar.backgroundColor = UIColor(color).cgColor
    }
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
