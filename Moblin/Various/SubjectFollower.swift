import CoreGraphics
import CoreVideo
import Foundation

private let followerQueue = DispatchQueue(label: "com.eerimoq.subject-follower", qos: .userInitiated)
private let trackerQueue = DispatchQueue(label: "com.eerimoq.subject-tracker", qos: .userInitiated)
private let stepInterval = 0.04
private let frameInterval = 1.0 / 16
private let captureDelay = 0.03
private let lostSeconds = 0.4
private let stickThreshold = 0.06
private let stickReleaseSeconds = 0.4
private let singlePressSeconds = 0.5

let subjectFollower = SubjectFollower()

protocol SubjectFollowerDelegate: AnyObject, Sendable {
    func subjectFollowerSubject(box: CGRect?)
    func subjectFollowerGimbal(state: OsmoMobileState)
    func subjectFollowerConnected(gimbalId: UUID)
    func subjectFollowerBattery(percent: Int)
    func subjectFollowerTrigger()
    func subjectFollowerModeButton()
    func subjectFollowerSteering(camera: String, steering: FollowSteering?)
    func subjectFollowerLearning(on: Bool)
}

struct SubjectFollowerSettings: Equatable {
    var speed: FollowSpeed
    var steerings: [String: FollowSteering]
}

private final class GimbalButton: @unchecked Sendable {
    private let timer = SimpleTimer(queue: followerQueue)
    private var pressed = false
    private var presses = 0

    func reset() {
        timer.stop()
        pressed = false
        presses = 0
    }

    func update(pressed: Bool, onSinglePress: @escaping @Sendable () -> Void) {
        defer {
            self.pressed = pressed
        }
        guard pressed, !self.pressed else {
            return
        }
        presses += 1
        timer.startSingleShot(timeout: singlePressSeconds) { [weak self] in
            guard let self else {
                return
            }
            if presses == 1, !self.pressed {
                onSinglePress()
            }
            presses = 0
        }
    }
}

final class SubjectFollower: @unchecked Sendable {
    private let lock = NSLock()
    private var wantsFrames = false
    private var processing = false
    private var latestFrameTime = 0.0

    private let tracker = SubjectTracker()

    private lazy var gimbal = OsmoMobile(queue: followerQueue)
    private let stepTimer = SimpleTimer(queue: followerQueue)
    private let triggerButton = GimbalButton()
    private let modeButton = GimbalButton()
    private var controller = FollowController()
    private var following = false
    private var latestSubjectTime = 0.0
    private var subject: TrackedSubject?
    private var framing: FollowPoint?
    private var stickReleaseTime: Double?
    private var moving = false
    private var batteryPercent: Int?
    private var camera: String?
    private var steerings: [String: FollowSteering] = [:]
    private var learning = false
    weak var delegate: (any SubjectFollowerDelegate)?

    func start(settings: SubjectFollowerSettings, gimbalId: UUID?) {
        followerQueue.async {
            self.startInternal(settings: settings, gimbalId: gimbalId)
        }
    }

    func stop() {
        followerQueue.async {
            self.stopInternal()
        }
    }

    func disconnect() {
        followerQueue.async {
            self.gimbal.stop()
        }
    }

    func setSettings(settings: SubjectFollowerSettings) {
        followerQueue.async {
            self.setSettingsInternal(settings: settings)
        }
    }

    func setView(view: FollowView?) {
        followerQueue.async {
            self.setViewInternal(view: view)
        }
    }

    func select(point: CGPoint) {
        trackerQueue.async {
            self.tracker.select(point: point)
        }
        followerQueue.async {
            self.framing = nil
            self.controller.stop()
        }
    }

    func append(imageBuffer: CVPixelBuffer) {
        let now = ProcessInfo.processInfo.systemUptime
        guard shouldProcess(now: now) else {
            return
        }
        nonisolated(unsafe) let imageBuffer = imageBuffer
        trackerQueue.async {
            let subject = autoreleasepool {
                self.tracker.process(imageBuffer: imageBuffer, time: now)
            }
            self.lock.withLock {
                self.processing = false
            }
            followerQueue.async {
                self.handleSubject(subject: subject, time: now - captureDelay)
            }
        }
    }

    private func shouldProcess(now: Double) -> Bool {
        lock.withLock {
            guard wantsFrames, !processing, now - latestFrameTime >= frameInterval else {
                return false
            }
            processing = true
            latestFrameTime = now
            return true
        }
    }

    private func setWantsFrames(_ on: Bool) {
        lock.withLock {
            wantsFrames = on
        }
    }

    private func startInternal(settings: SubjectFollowerSettings, gimbalId: UUID?) {
        gimbal.delegate = self
        gimbal.start(gimbalId: gimbalId)
        setSettingsInternal(settings: settings)
        controller.stop()
        framing = nil
        subject = nil
        following = true
        followLargestPerson()
        stepTimer.startPeriodic(interval: stepInterval) { [weak self] in
            self?.step()
        }
    }

    private func stopInternal() {
        following = false
        setWantsFrames(false)
        stepTimer.stop()
        controller.stop()
        updateLearning()
        stopMoving()
        subject = nil
        delegate?.subjectFollowerSubject(box: nil)
    }

    private func setSettingsInternal(settings: SubjectFollowerSettings) {
        controller.speed = settings.speed
        steerings = settings.steerings
        updateSteering()
    }

    private func setViewInternal(view: FollowView?) {
        setWantsFrames(following && view != nil)
        guard let view else {
            lose()
            return
        }
        if let camera, camera != view.camera {
            framing = nil
            followLargestPerson()
        }
        camera = view.camera
        controller.setView(view)
        updateSteering()
    }

    private func updateSteering() {
        guard let camera, controller.steering != steerings[camera] else {
            return
        }
        controller.steering = steerings[camera]
    }

    private func saveSteering() {
        guard let camera, controller.steering != steerings[camera] else {
            return
        }
        steerings[camera] = controller.steering
        logger.info("subject-follower: Steering for \(camera) is \(String(describing: controller.steering))")
        delegate?.subjectFollowerSteering(camera: camera, steering: controller.steering)
    }

    private func updateLearning() {
        guard learning != controller.learning else {
            return
        }
        learning = controller.learning
        delegate?.subjectFollowerLearning(on: learning)
    }

    private func followLargestPerson() {
        trackerQueue.async {
            self.tracker.followLargestPerson()
        }
    }

    private func handleSubject(subject: TrackedSubject?, time: Double) {
        guard following, let subject else {
            return
        }
        self.subject = subject
        latestSubjectTime = time
        delegate?.subjectFollowerSubject(box: subject.box)
        guard gimbal.isConnected(), stickReleaseTime == nil else {
            return
        }
        controller.observe(time: time, aim: subject.aim, target: framing ?? subject.target)
        saveSteering()
    }

    private func lose() {
        controller.lost()
        guard subject != nil else {
            return
        }
        subject = nil
        delegate?.subjectFollowerSubject(box: nil)
    }

    private func step() {
        defer {
            updateLearning()
        }
        let now = ProcessInfo.processInfo.systemUptime
        if now - latestSubjectTime > lostSeconds {
            lose()
        }
        if let stickReleaseTime {
            guard now >= stickReleaseTime else {
                return
            }
            self.stickReleaseTime = nil
            if let subject {
                framing = FollowPoint(x: subject.aim.x.clamped(to: 0.2 ... 0.8),
                                      y: subject.aim.y.clamped(to: 0.2 ... 0.8))
            }
        }
        guard gimbal.isConnected() else {
            controller.stop()
            moving = false
            return
        }
        let command = controller.step(time: now)
        if command == .stop {
            stopMoving()
        } else {
            moving = true
            _ = gimbal.move(yaw: command.yaw, pitch: command.pitch)
        }
    }

    private func stopMoving() {
        if moving, gimbal.move(yaw: 0, pitch: 0) || !gimbal.isConnected() {
            moving = false
        }
    }

    private func handleStick(x: Double, y: Double) {
        guard following else {
            return
        }
        if abs(x) > stickThreshold || abs(y) > stickThreshold {
            if stickReleaseTime == nil {
                controller.stop()
                moving = false
            }
            stickReleaseTime = .infinity
        } else if stickReleaseTime == .infinity {
            stickReleaseTime = ProcessInfo.processInfo.systemUptime + stickReleaseSeconds
        }
    }
}

extension SubjectFollower: OsmoMobileDelegate {
    func osmoMobileState(state: OsmoMobileState) {
        stickReleaseTime = nil
        triggerButton.reset()
        modeButton.reset()
        batteryPercent = nil
        delegate?.subjectFollowerGimbal(state: state)
    }

    func osmoMobileConnected(gimbalId: UUID) {
        delegate?.subjectFollowerConnected(gimbalId: gimbalId)
    }

    func osmoMobileEvent(event: OsmoMobileEvent) {
        switch event {
        case let .controls(stickX, stickY, trigger, mode):
            handleStick(x: stickX, y: stickY)
            triggerButton.update(pressed: trigger) { [weak self] in
                self?.delegate?.subjectFollowerTrigger()
            }
            modeButton.update(pressed: mode) { [weak self] in
                self?.delegate?.subjectFollowerModeButton()
            }
        case let .battery(percent):
            guard percent != batteryPercent else {
                return
            }
            batteryPercent = percent
            delegate?.subjectFollowerBattery(percent: percent)
        }
    }
}
