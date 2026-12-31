import AVFoundation
import CallKit

private let micSettleSeconds = 3.0
private let micCheckSteps = 12
private let micCheckStepNanoseconds: UInt64 = 250_000_000
private let silentLevel: Float = -120

@MainActor
class VirlCalls: NSObject, ObservableObject {
    @Published var notice: String?
    @Published var isBlurring = false
    var isOnCall = false
    var onChange: (@MainActor () -> Void)?
    let timer = MainTimer()
    private let observer = CXCallObserver()
    private var takenMics: Set<ObjectIdentifier> = []
    private var takenCameras: Set<ObjectIdentifier> = []

    func start(onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        observer.setDelegate(self, queue: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(wasInterrupted),
                                               name: .AVCaptureSessionWasInterrupted,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(interruptionEnded),
                                               name: .AVCaptureSessionInterruptionEnded,
                                               object: nil)
    }

    func isMicTaken() -> Bool {
        !takenMics.isEmpty
    }

    func isCameraTaken() -> Bool {
        !takenCameras.isEmpty
    }

    func forgetTaken() {
        takenMics.removeAll()
        takenCameras.removeAll()
    }

    @objc
    private nonisolated func wasInterrupted(_ notification: Notification) {
        guard let session = notification.object as? AVCaptureSession else {
            return
        }
        let id = ObjectIdentifier(session)
        let reason = notification.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int
        DispatchQueue.main.async {
            if reason == AVCaptureSession.InterruptionReason.audioDeviceInUseByAnotherClient.rawValue {
                self.takenMics.insert(id)
            } else {
                self.takenCameras.insert(id)
            }
        }
    }

    @objc
    private nonisolated func interruptionEnded(_ notification: Notification) {
        guard let session = notification.object as? AVCaptureSession else {
            return
        }
        let id = ObjectIdentifier(session)
        DispatchQueue.main.async {
            self.takenMics.remove(id)
            self.takenCameras.remove(id)
        }
    }
}

extension VirlCalls: CXCallObserverDelegate {
    nonisolated func callObserver(_ callObserver: CXCallObserver, callChanged _: CXCall) {
        let isOnCall = callObserver.calls.contains { !$0.hasEnded && ($0.hasConnected || $0.isOutgoing) }
        DispatchQueue.main.async {
            guard isOnCall != self.isOnCall else {
                return
            }
            self.isOnCall = isOnCall
            self.onChange?()
        }
    }
}

extension Model {
    func setupCalls() {
        calls.start { [weak self] in
            self?.callChanged()
        }
    }

    func setCallBlur(on: Bool) {
        guard on != calls.isBlurring else {
            return
        }
        calls.isBlurring = on
        sceneUpdated(updateRemoteScene: false)
    }

    private func callChanged() {
        if calls.isOnCall {
            callStarted()
        } else {
            callEnded()
        }
    }

    private func callStarted() {
        if database.virl.blurOnCalls {
            setCallBlur(on: true)
        }
        calls.timer.startPeriodic(interval: 1, initial: 1) { [weak self] in
            self?.updateCallNotice()
        }
    }

    private func callEnded() {
        calls.timer.stop()
        calls.notice = nil
        setCallBlur(on: false)
        guard !isChatPhone() else {
            return
        }
        calls.timer.startSingleShot(timeout: micSettleSeconds) { [weak self] in
            Task { @MainActor in
                await self?.checkAfterCall()
            }
        }
    }

    private func isOnAir() -> Bool {
        isLive || isRecording
    }

    private func updateCallNotice() {
        guard calls.isOnCall, isOnAir() else {
            calls.notice = nil
            return
        }
        let notice = if audio.muted {
            String(localized: "On a call. You're muted for viewers")
        } else if calls.isMicTaken() || media.getAudioLevel() < silentLevel {
            calls.isCameraTaken()
                ? String(localized: "On a call. Viewers can't hear you and your picture is frozen")
                : String(localized: "On a call. Viewers can't hear you")
        } else {
            String(localized: "On a call. Viewers can still hear you")
        }
        if notice != calls.notice {
            calls.notice = notice
        }
    }

    private func checkAfterCall() async {
        guard !calls.isOnCall else {
            return
        }
        if calls.isCameraTaken(), isAppActive {
            sceneUpdated(attachCamera: true, updateRemoteScene: false)
        }
        guard mic.current.isAudioSession(), !database.debug.audioMixer else {
            calls.forgetTaken()
            return
        }
        guard !audio.muted else {
            calls.forgetTaken()
            if isOnAir() {
                makeWarningToast(title: String(localized: "Call ended"),
                                 subTitle: String(localized: "You're still muted for viewers."))
            }
            return
        }
        var isBack = await isMicHeard()
        if !isBack, !calls.isOnCall, !audio.muted {
            setupAudioSession()
            selectMicDefault(mic: mic.current)
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            isBack = await isMicHeard()
        }
        guard !calls.isOnCall, !audio.muted else {
            return
        }
        calls.forgetTaken()
        guard isOnAir() else {
            return
        }
        if isBack {
            makeToast(title: String(localized: "Call ended"),
                      subTitle: String(localized: "Viewers can hear you again."))
        } else {
            makeWarningToast(title: String(localized: "Your mic may still be silent"),
                             subTitle: String(localized: "Say something and watch the sound meter."),
                             vibrate: true)
        }
    }

    private func isMicHeard() async -> Bool {
        for _ in 0 ..< micCheckSteps {
            if media.getAudioLevel() > silentLevel {
                return true
            }
            try? await Task.sleep(nanoseconds: micCheckStepNanoseconds)
        }
        return false
    }
}
