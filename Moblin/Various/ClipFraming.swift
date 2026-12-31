import Foundation

private let shareOfTimeNeeded = 0.35
private let smoothSeconds = 1.1
private let sameSubjectDistance = 0.25

struct ClipSubject: Equatable {
    let center: Double
    let size: Double
}

struct ClipFraming {
    private var times: [Double] = []
    private var centers: [Double] = []

    init?(samples: [(time: Double, subjects: [ClipSubject])]) {
        var previous: Double?
        var found: [(time: Double, center: Double)] = []
        for sample in samples {
            guard let center = ClipFraming.pick(subjects: sample.subjects, previous: previous) else {
                continue
            }
            previous = center
            found.append((sample.time, center))
        }
        guard !samples.isEmpty, Double(found.count) >= shareOfTimeNeeded * Double(samples.count),
              !found.isEmpty
        else {
            return nil
        }
        times = samples.map(\.time)
        centers = times.map { time in
            ClipFraming.smooth(found: found, time: time)
        }
    }

    private static func pick(subjects: [ClipSubject], previous: Double?) -> Double? {
        let largest = subjects.max { $0.size < $1.size }
        guard let previous, let largest else {
            return largest?.center
        }
        let nearest = subjects.min { abs($0.center - previous) < abs($1.center - previous) }
        if let nearest, abs(nearest.center - previous) < sameSubjectDistance,
           nearest.size > 0.5 * largest.size
        {
            return nearest.center
        }
        return largest.center
    }

    private static func smooth(found: [(time: Double, center: Double)], time: Double) -> Double {
        var sum = 0.0
        var weights = 0.0
        for sample in found {
            let distance = (sample.time - time) / smoothSeconds
            let weight = exp(-distance * distance / 2)
            sum += weight * sample.center
            weights += weight
        }
        if weights > 0.001 {
            return sum / weights
        }
        return found.min { abs($0.time - time) < abs($1.time - time) }?.center ?? 0.5
    }

    func center(at time: Double) -> Double {
        guard let next = times.firstIndex(where: { $0 >= time }) else {
            return centers.last ?? 0.5
        }
        guard next > 0 else {
            return centers[0]
        }
        let part = (time - times[next - 1]) / max(times[next] - times[next - 1], 0.001)
        return centers[next - 1] + (centers[next] - centers[next - 1]) * part
    }
}
