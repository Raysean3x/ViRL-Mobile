import SwiftUI
import UIKit

private class TouchCountRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private let onChange: (Int) -> Void

    init(onChange: @escaping (Int) -> Void) {
        self.onChange = onChange
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_: Set<UITouch>, with event: UIEvent) {
        count(event: event)
    }

    override func touchesEnded(_: Set<UITouch>, with event: UIEvent) {
        count(event: event)
    }

    override func touchesCancelled(_: Set<UITouch>, with event: UIEvent) {
        count(event: event)
    }

    override func canPrevent(_: UIGestureRecognizer) -> Bool {
        false
    }

    override func canBePrevented(by _: UIGestureRecognizer) -> Bool {
        false
    }

    func gestureRecognizer(_: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer) -> Bool
    {
        true
    }

    private func count(event: UIEvent) {
        let touches = event.allTouches ?? []
        let count = touches.count(where: { $0.phase != .ended && $0.phase != .cancelled })
        onChange(count)
        if count == 0 {
            state = .failed
        }
    }
}

private class TouchCountUIView: UIView {
    private var recognizer: TouchCountRecognizer?
    var onChange: ((Int) -> Void)?

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if let recognizer {
            recognizer.view?.removeGestureRecognizer(recognizer)
        }
        recognizer = nil
        guard let newWindow else {
            return
        }
        let recognizer = TouchCountRecognizer { [weak self] count in
            self?.onChange?(count)
        }
        newWindow.addGestureRecognizer(recognizer)
        self.recognizer = recognizer
    }
}

struct TouchCountView: UIViewRepresentable {
    let onChange: (Int) -> Void

    func makeUIView(context _: Context) -> UIView {
        let view = TouchCountUIView()
        view.isUserInteractionEnabled = false
        view.onChange = onChange
        return view
    }

    func updateUIView(_: UIView, context _: Context) {}
}
