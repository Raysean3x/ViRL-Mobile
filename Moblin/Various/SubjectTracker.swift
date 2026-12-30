import CoreGraphics
import Foundation
import Vision

private let relockSeconds = 2.0
private let objectLostConfidence: Float = 0.3
private let objectLostSeconds = 1.5
private let largestObjectSize = 0.8

struct TrackedSubject {
    let box: CGRect
    let aim: FollowPoint
    let target: FollowPoint
    let isPerson: Bool
}

enum TrackedSubjectKind {
    case person
    case object
}

final class SubjectTracker {
    private(set) var kind: TrackedSubjectKind = .person
    private var pick: CGPoint?
    private var latestBox: CGRect?
    private var latestTime = 0.0
    private var sequenceHandler = VNSequenceRequestHandler()
    private var objectObservation: VNDetectedObjectObservation?

    func followLargestPerson() {
        kind = .person
        pick = nil
        latestBox = nil
        objectObservation = nil
    }

    func select(point: CGPoint) {
        pick = point
    }

    func process(imageBuffer: CVPixelBuffer, time: Double) -> TrackedSubject? {
        if let pick {
            self.pick = nil
            return handlePick(imageBuffer: imageBuffer, time: time, point: pick)
        }
        switch kind {
        case .person:
            return trackPerson(imageBuffer: imageBuffer, time: time)
        case .object:
            return trackObject(imageBuffer: imageBuffer, time: time)
        }
    }

    private func handlePick(imageBuffer: CVPixelBuffer, time: Double, point: CGPoint) -> TrackedSubject? {
        let person = detectPersons(imageBuffer: imageBuffer)
            .filter { $0.insetBy(dx: -0.02, dy: -0.02).contains(point) }
            .min { area($0) < area($1) }
        if let person {
            kind = .person
            objectObservation = nil
            return makePerson(box: person, time: time)
        }
        kind = .object
        sequenceHandler = VNSequenceRequestHandler()
        let box = findObject(imageBuffer: imageBuffer, point: point)
        objectObservation = VNDetectedObjectObservation(boundingBox: flip(box))
        return makeObject(box: box, time: time)
    }

    private func trackPerson(imageBuffer: CVPixelBuffer, time: Double) -> TrackedSubject? {
        let persons = detectPersons(imageBuffer: imageBuffer)
        guard let latestBox, time - latestTime < relockSeconds else {
            guard let person = persons.max(by: { area($0) < area($1) }) else {
                return nil
            }
            return makePerson(box: person, time: time)
        }
        let reach = max(latestBox.width, 0.05) * (1 + 1.5 * (time - latestTime))
        let person = persons
            .filter { distance($0, latestBox) < reach && isSimilarSize($0, latestBox) }
            .min { distance($0, latestBox) < distance($1, latestBox) }
        guard let person else {
            return nil
        }
        return makePerson(box: person, time: time)
    }

    private func trackObject(imageBuffer: CVPixelBuffer, time: Double) -> TrackedSubject? {
        guard let objectObservation else {
            return nil
        }
        let request = VNTrackObjectRequest(detectedObjectObservation: objectObservation)
        request.trackingLevel = .accurate
        try? sequenceHandler.perform([request], on: imageBuffer)
        guard let observation = request.results?.first as? VNDetectedObjectObservation,
              observation.confidence >= objectLostConfidence
        else {
            if time - latestTime > objectLostSeconds {
                self.objectObservation = nil
            }
            return nil
        }
        self.objectObservation = observation
        return makeObject(box: flip(observation.boundingBox), time: time)
    }

    func detectHand(imageBuffer: CVPixelBuffer, near subject: CGRect?) -> HandShape? {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = subject == nil ? 2 : 4
        guard (try? VNImageRequestHandler(cvPixelBuffer: imageBuffer).perform([request])) != nil else {
            return nil
        }
        let width = Double(CVPixelBufferGetWidth(imageBuffer))
        let height = Double(CVPixelBufferGetHeight(imageBuffer))
        let aspectRatio = width / height
        let hands = (request.results ?? [])
            .compactMap { makeHand(observation: $0, aspectRatio: aspectRatio) }
            .filter { hand in
                guard let subject else {
                    return true
                }
                let wrist = CGPoint(x: hand.wrist.x / aspectRatio, y: hand.wrist.y)
                return subject.insetBy(dx: -subject.width * 0.6, dy: -subject.height * 0.4).contains(wrist)
            }
        return hands.filter { $0.sign() != nil }.max { $0.size() < $1.size() }
    }

    private func makeHand(observation: VNHumanHandPoseObservation, aspectRatio: Double) -> HandShape? {
        guard let points = try? observation.recognizedPoints(.all) else {
            return nil
        }
        func point(_ name: VNHumanHandPoseObservation.JointName) -> HandPoint? {
            guard let point = points[name], point.confidence > 0.3 else {
                return nil
            }
            return HandPoint(x: point.location.x * aspectRatio, y: 1 - point.location.y)
        }
        func finger(_ base: VNHumanHandPoseObservation.JointName,
                    _ middle: VNHumanHandPoseObservation.JointName,
                    _ tip: VNHumanHandPoseObservation.JointName) -> HandFingerPoints?
        {
            guard let base = point(base), let middle = point(middle), let tip = point(tip) else {
                return nil
            }
            return HandFingerPoints(base: base, middle: middle, tip: tip)
        }
        guard let wrist = point(.wrist) else {
            return nil
        }
        var fingers: [HandFinger: HandFingerPoints] = [:]
        fingers[.index] = finger(.indexMCP, .indexPIP, .indexTip)
        fingers[.middle] = finger(.middleMCP, .middlePIP, .middleTip)
        fingers[.ring] = finger(.ringMCP, .ringPIP, .ringTip)
        fingers[.little] = finger(.littleMCP, .littlePIP, .littleTip)
        return HandShape(wrist: wrist, thumbTip: point(.thumbTip), fingers: fingers)
    }

    private func detectPersons(imageBuffer: CVPixelBuffer) -> [CGRect] {
        let bodyRequest = VNDetectHumanRectanglesRequest()
        bodyRequest.upperBodyOnly = true
        let faceRequest = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: imageBuffer)
        guard (try? handler.perform([bodyRequest, faceRequest])) != nil else {
            return []
        }
        let bodies = (bodyRequest.results ?? [])
            .filter { $0.confidence > 0.4 }
            .map { flip($0.boundingBox) }
        let faces = (faceRequest.results ?? [])
            .map { flip($0.boundingBox) }
            .filter { face in !bodies.contains { $0.contains(CGPoint(x: face.midX, y: face.midY)) } }
            .map(expandFace)
        return bodies + faces
    }

    private func expandFace(_ face: CGRect) -> CGRect {
        let width: CGFloat = face.width * 2.2
        let height: CGFloat = face.height * 2.8
        let x: CGFloat = face.midX - width / 2
        let y: CGFloat = face.minY - face.height * 0.35
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private func findObject(imageBuffer: CVPixelBuffer, point: CGPoint) -> CGRect {
        let request = VNGenerateObjectnessBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cvPixelBuffer: imageBuffer).perform([request])
        let objects: [VNRectangleObservation] = request.results?.first?.salientObjects ?? []
        let boxes: [CGRect] = objects.map { flip($0.boundingBox) }
        let box = boxes
            .filter { $0.contains(point) && max($0.width, $0.height) < largestObjectSize }
            .min { area($0) < area($1) }
        if let box {
            return box
        }
        let width = Double(CVPixelBufferGetWidth(imageBuffer))
        let height = Double(CVPixelBufferGetHeight(imageBuffer))
        let side = 0.22 * min(width, height)
        let boxWidth: CGFloat = side / width
        let boxHeight: CGFloat = side / height
        let square = CGRect(origin: point, size: .zero).insetBy(dx: -boxWidth / 2, dy: -boxHeight / 2)
        return square.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    private func makePerson(box: CGRect, time: Double) -> TrackedSubject {
        latestBox = box
        latestTime = time
        return TrackedSubject(box: box,
                              aim: FollowPoint(x: box.midX, y: box.minY + 0.22 * box.height),
                              target: FollowPoint(x: 0.5, y: 0.36),
                              isPerson: true)
    }

    private func makeObject(box: CGRect, time: Double) -> TrackedSubject {
        latestBox = box
        latestTime = time
        return TrackedSubject(box: box,
                              aim: FollowPoint(x: box.midX, y: box.midY),
                              target: FollowPoint(x: 0.5, y: 0.5),
                              isPerson: false)
    }

    private func flip(_ box: CGRect) -> CGRect {
        CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
    }

    private func area(_ box: CGRect) -> Double {
        box.width * box.height
    }

    private func distance(_ first: CGRect, _ second: CGRect) -> Double {
        hypot(first.midX - second.midX, first.midY - second.midY)
    }

    private func isSimilarSize(_ first: CGRect, _ second: CGRect) -> Bool {
        let ratio = first.width / max(second.width, 0.001)
        return ratio > 0.4 && ratio < 2.5
    }
}
