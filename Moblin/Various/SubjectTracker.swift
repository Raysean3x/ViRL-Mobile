import CoreGraphics
import CoreImage
import Foundation
import Vision

private let sameSubjectOverlap = 0.4
private let traceSeconds = 4.0
private let smallHeight = 0.22
private let wholePictureInterval = 4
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
    case nothing
}

final class SubjectTracker {
    private(set) var kind: TrackedSubjectKind = .person
    private var pick: CGPoint?
    private var latestBox: CGRect?
    private var latestTime = 0.0
    private var sequenceHandler = VNSequenceRequestHandler()
    private var objectObservation: VNDetectedObjectObservation?
    private var matcher = SubjectMatcher()
    private var traceHandler = VNSequenceRequestHandler()
    private var traceObservation: VNDetectedObjectObservation?
    private var traceStartTime = 0.0
    private var frameCount = 0

    func followLargestPerson() {
        kind = .person
        pick = nil
        latestBox = nil
        objectObservation = nil
        matcher.reset()
        traceObservation = nil
    }

    func select(point: CGPoint) {
        pick = point
    }

    func release() {
        followLargestPerson()
        kind = .nothing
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
        case .nothing:
            return nil
        }
    }

    private func handlePick(imageBuffer: CVPixelBuffer, time: Double, point: CGPoint) -> TrackedSubject? {
        let person = detectPersons(imageBuffer: imageBuffer, wholeBodies: true)
            .filter { $0.insetBy(dx: -0.02, dy: -0.02).contains(point) }
            .min { area($0) < area($1) }
        if let person {
            kind = .person
            objectObservation = nil
            let look = makeLooks(imageBuffer: imageBuffer, boxes: [person]).first ?? nil
            matcher.start(candidate: SubjectCandidate(box: person, look: look), time: time)
            startTrace(box: person, time: time)
            return makePerson(box: person, time: time)
        }
        kind = .object
        sequenceHandler = VNSequenceRequestHandler()
        let box = findObject(imageBuffer: imageBuffer, point: point)
        objectObservation = VNDetectedObjectObservation(boundingBox: flip(box))
        return makeObject(box: box, time: time)
    }

    private func trackPerson(imageBuffer: CVPixelBuffer, time: Double) -> TrackedSubject? {
        let traced = trace(imageBuffer: imageBuffer)
        let persons = findPersons(imageBuffer: imageBuffer, traced: traced?.box, time: time)
        let looks = makeLooks(imageBuffer: imageBuffer, boxes: persons + (traced.map { [$0.box] } ?? []))
        let candidates = persons.enumerated()
            .map { SubjectCandidate(box: $0.element, look: looks[$0.offset]) }
        let subjectTrace = traced.map {
            SubjectTrace(box: $0.box, confidence: $0.confidence, look: looks[persons.count])
        }
        switch matcher.update(time: time, candidates: candidates, trace: subjectTrace) {
        case let .found(index):
            let box = persons[index]
            if traced.map({ overlap($0.box, box) < sameSubjectOverlap }) ?? true
                || time - traceStartTime > traceSeconds
            {
                startTrace(box: box, time: time)
            }
            return makePerson(box: box, time: time)
        case .bridged:
            return traced.map { makePerson(box: $0.box, time: time) }
        case .none:
            return nil
        }
    }

    private func startTrace(box: CGRect, time: Double) {
        let box = box.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard box.width > 0.01, box.height > 0.01 else {
            traceObservation = nil
            return
        }
        traceHandler = VNSequenceRequestHandler()
        traceObservation = VNDetectedObjectObservation(boundingBox: flip(box))
        traceStartTime = time
    }

    private func trace(imageBuffer: CVPixelBuffer) -> (box: CGRect, confidence: Double)? {
        guard let traceObservation else {
            return nil
        }
        let request = VNTrackObjectRequest(detectedObjectObservation: traceObservation)
        request.trackingLevel = .fast
        try? traceHandler.perform([request], on: imageBuffer)
        guard let observation = request.results?.first as? VNDetectedObjectObservation,
              observation.confidence > 0.1
        else {
            self.traceObservation = nil
            return nil
        }
        self.traceObservation = observation
        return (flip(observation.boundingBox), Double(observation.confidence))
    }

    private func findPersons(imageBuffer: CVPixelBuffer, traced: CGRect?, time: Double) -> [CGRect] {
        frameCount += 1
        guard let expected = matcher.expectedBox(time: time) else {
            return detectPersons(imageBuffer: imageBuffer, wholeBodies: true)
        }
        var persons: [CGRect] = []
        let isSmall = expected.height < smallHeight
        if !isSmall || frameCount % wholePictureInterval == 0 {
            persons = detectPersons(imageBuffer: imageBuffer, wholeBodies: false)
        }
        if persons.contains(where: { overlap($0, traced ?? expected) > sameSubjectOverlap }) {
            return persons
        }
        let closer = detectPersons(imageBuffer: imageBuffer,
                                   region: makeRegion(around: traced ?? expected),
                                   wholeBodies: true)
        return persons + closer.filter { person in
            !persons.contains { overlap($0, person) > sameSubjectOverlap }
        }
    }

    private func makeRegion(around box: CGRect) -> CGRect {
        box.insetBy(dx: -max(box.width * 1.2, 0.08), dy: -max(box.height * 0.8, 0.1))
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    private func makeLooks(imageBuffer: CVPixelBuffer, boxes: [CGRect]) -> [SubjectLook?] {
        let nothing = [SubjectLook?](repeating: nil, count: boxes.count)
        let format = CVPixelBufferGetPixelFormatType(imageBuffer)
        guard !boxes.isEmpty,
              format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
              || format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
              CVPixelBufferLockBaseAddress(imageBuffer, .readOnly) == kCVReturnSuccess
        else {
            return nothing
        }
        defer {
            CVPixelBufferUnlockBaseAddress(imageBuffer, .readOnly)
        }
        guard let brightness = CVPixelBufferGetBaseAddressOfPlane(imageBuffer, 0),
              let chroma = CVPixelBufferGetBaseAddressOfPlane(imageBuffer, 1)
        else {
            return nothing
        }
        let picture = SubjectPicture(
            brightness: UnsafePointer(brightness.assumingMemoryBound(to: UInt8.self)),
            brightnessStride: CVPixelBufferGetBytesPerRowOfPlane(imageBuffer, 0),
            chroma: UnsafePointer(chroma.assumingMemoryBound(to: UInt8.self)),
            chromaStride: CVPixelBufferGetBytesPerRowOfPlane(imageBuffer, 1),
            width: CVPixelBufferGetWidth(imageBuffer) & ~1,
            height: CVPixelBufferGetHeight(imageBuffer) & ~1
        )
        let average = picture.averageBrightness()
        return boxes.map { picture.look(box: $0, average: average) }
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

    private func detectPersons(imageBuffer: CVPixelBuffer, region: CGRect, wholeBodies: Bool) -> [CGRect] {
        let image = CIImage(cvPixelBuffer: imageBuffer)
        let imageWidth = Double(image.extent.width)
        let imageHeight = Double(image.extent.height)
        let wanted = CGRect(x: Double(region.minX) * imageWidth,
                            y: (1 - Double(region.maxY)) * imageHeight,
                            width: Double(region.width) * imageWidth,
                            height: Double(region.height) * imageHeight)
        let area = wanted.integral.intersection(image.extent)
        guard area.width >= 32, area.height >= 32 else {
            return []
        }
        let part = image
            .cropped(to: area)
            .transformed(by: CGAffineTransform(translationX: -area.minX, y: -area.minY))
        let persons = detectPersons(handler: VNImageRequestHandler(ciImage: part),
                                    aspectRatio: area.width / area.height,
                                    wholeBodies: wholeBodies)
        let left = Double(area.minX) / imageWidth
        let top = 1 - Double(area.maxY) / imageHeight
        let width = Double(area.width) / imageWidth
        let height = Double(area.height) / imageHeight
        return persons.map { person in
            CGRect(x: left + Double(person.minX) * width,
                   y: top + Double(person.minY) * height,
                   width: Double(person.width) * width,
                   height: Double(person.height) * height)
        }
    }

    private func detectPersons(imageBuffer: CVPixelBuffer, wholeBodies: Bool) -> [CGRect] {
        let width = Double(CVPixelBufferGetWidth(imageBuffer))
        let height = Double(CVPixelBufferGetHeight(imageBuffer))
        return detectPersons(handler: VNImageRequestHandler(cvPixelBuffer: imageBuffer),
                             aspectRatio: width / height,
                             wholeBodies: wholeBodies)
    }

    private func detectPersons(handler: VNImageRequestHandler,
                               aspectRatio: Double,
                               wholeBodies: Bool) -> [CGRect]
    {
        let upperRequest = VNDetectHumanRectanglesRequest()
        upperRequest.upperBodyOnly = true
        let wholeRequest = VNDetectHumanRectanglesRequest()
        wholeRequest.upperBodyOnly = false
        let faceRequest = VNDetectFaceRectanglesRequest()
        let requests: [VNRequest] = wholeBodies
            ? [upperRequest, wholeRequest, faceRequest]
            : [upperRequest, faceRequest]
        guard (try? handler.perform(requests)) != nil else {
            return []
        }
        var persons = (upperRequest.results ?? [])
            .filter { $0.confidence > 0.4 }
            .map { flip($0.boundingBox) }
        if wholeBodies {
            for observation in wholeRequest.results ?? [] where observation.confidence > 0.4 {
                let person = upperHalf(flip(observation.boundingBox), aspectRatio: aspectRatio)
                if !persons.contains(where: { overlap($0, person) > sameSubjectOverlap }) {
                    persons.append(person)
                }
            }
        }
        let faces = (faceRequest.results ?? [])
            .map { flip($0.boundingBox) }
            .filter { face in !persons.contains { $0.contains(CGPoint(x: face.midX, y: face.midY)) } }
            .map(expandFace)
        return persons + faces
    }

    private func upperHalf(_ box: CGRect, aspectRatio: Double) -> CGRect {
        guard box.height > 2 * box.width * aspectRatio else {
            return box
        }
        return CGRect(x: box.minX, y: box.minY, width: box.width, height: box.height * 0.52)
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

    private func overlap(_ first: CGRect, _ second: CGRect) -> Double {
        let both = first.intersection(second)
        guard !both.isNull else {
            return 0
        }
        return area(both) / max(area(first) + area(second) - area(both), 0.0001)
    }
}
