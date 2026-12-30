import Foundation

private let smoothSeconds = 1.2
private let courseSpeed = 0.6

struct GameMapPlace: Equatable {
    var point: GameMapPoint
    var course: Double
    var speed: Double
}

private struct GameMapSample {
    let time: Double
    let place: GameMapPlace?
}

private func turn(from: Double, to: Double, part: Double) -> Double {
    let delta = gameMapTurn(from: from, to: to)
    let course = from + delta * part
    return course < 0 ? course + 360 : course >= 360 ? course - 360 : course
}

func gameMapTurn(from: Double, to: Double) -> Double {
    (to - from + 540).truncatingRemainder(dividingBy: 360) - 180
}

struct GameMapMotion {
    var delay = 0.0
    private var samples: [GameMapSample] = []
    private var course = 0.0

    mutating func add(place: GameMapPlace?, time: Double) {
        var place = place
        if let speed = place?.speed, let newCourse = place?.course {
            if speed > courseSpeed, newCourse >= 0 {
                course = newCourse
            }
            place?.course = course
            place?.speed = max(speed, 0)
        }
        samples.append(GameMapSample(time: time, place: place))
        let shown = time - delay - smoothSeconds
        while samples.count > 2, samples[1].time < shown - 5 {
            samples.removeFirst()
        }
    }

    mutating func reset() {
        samples = []
    }

    func place(time: Double) -> GameMapPlace? {
        let time = time - delay - smoothSeconds
        guard let index = samples.lastIndex(where: { $0.time <= time }),
              let from = samples[index].place
        else {
            return nil
        }
        guard index + 1 < samples.count else {
            return from
        }
        let next = samples[index + 1]
        guard let to = next.place else {
            return nil
        }
        let part = min(max((time - samples[index].time) / max(next.time - samples[index].time, 0.001), 0), 1)
        guard from.point.distance(to: to.point) < 1000 else {
            return to
        }
        return GameMapPlace(
            point: GameMapPoint(
                latitude: from.point.latitude + (to.point.latitude - from.point.latitude) * part,
                longitude: from.point.longitude + (to.point.longitude - from.point.longitude) * part
            ),
            course: turn(from: from.course, to: to.course, part: part),
            speed: from.speed + (to.speed - from.speed) * part
        )
    }
}

struct GameMapView {
    var width: Double
    var height: Double
    var isRound: Bool
    var tilt: Double
    var centerY: Double

    func flatWidth() -> Double {
        width / (1 - 2 * tilt)
    }

    func reach() -> Double {
        hypot(flatWidth() / 2, height * max(centerY, 1 - centerY)) / height
    }

    func player() -> (x: Double, y: Double) {
        (flatWidth() / 2, height * centerY)
    }

    func clamp(x: Double, y: Double, margin: Double) -> (x: Double, y: Double) {
        let (playerX, playerY) = player()
        let middleX = flatWidth() / 2
        let isInside: (Double, Double) -> Bool = if isRound {
            { hypot($0 - middleX, $1 - height / 2) <= height / 2 - margin }
        } else {
            { abs($0 - middleX) <= width / 2 - margin && $1 >= margin && $1 <= height - margin }
        }
        guard !isInside(x, y) else {
            return (x, y)
        }
        var low = 0.0
        var high = 1.0
        for _ in 0 ..< 20 {
            let middle = (low + high) / 2
            if isInside(playerX + (x - playerX) * middle, playerY + (y - playerY) * middle) {
                low = middle
            } else {
                high = middle
            }
        }
        return (playerX + (x - playerX) * low, playerY + (y - playerY) * low)
    }
}

func gameMapSpan(meters: Double, speed: Double) -> Double {
    meters * (1 + min(max(speed - 3, 0) / 22, 1) * 1.6)
}
