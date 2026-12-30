import Foundation

private let metersPerDegree = 111_319.5
private let offRouteDistance = 60.0
private let arrivedDistance = 35.0
private let searchAheadDistance = 400.0

struct GameMapPoint: Codable, Equatable {
    var latitude: Double
    var longitude: Double

    func offset(from origin: GameMapPoint) -> (x: Double, y: Double) {
        var longitudeDelta = longitude - origin.longitude
        if longitudeDelta > 180 {
            longitudeDelta -= 360
        } else if longitudeDelta < -180 {
            longitudeDelta += 360
        }
        return (longitudeDelta * metersPerDegree * cos(origin.latitude * .pi / 180),
                (latitude - origin.latitude) * metersPerDegree)
    }

    func distance(to point: GameMapPoint) -> Double {
        let (x, y) = point.offset(from: self)
        return hypot(x, y)
    }
}

struct GameMapProgress: Equatable {
    var remaining = 0.0
    var offRoute = 0.0
    var hasArrived = false

    func isOffRoute(accuracy: Double) -> Bool {
        offRoute > offRouteDistance + max(accuracy, 0)
    }
}

struct GameMapRoute {
    let points: [GameMapPoint]
    let visible: [Bool]
    let seconds: Double
    private let distances: [Double]
    private var segment = 0
    private var along = 0.0
    private var position: GameMapPoint?

    init(points: [GameMapPoint], seconds: Double, isHidden: (GameMapPoint) -> Bool) {
        self.points = points
        self.seconds = seconds
        visible = points.map { !isHidden($0) }
        var distances: [Double] = []
        var total = 0.0
        for (index, point) in points.enumerated() {
            if index > 0 {
                total += points[index - 1].distance(to: point)
            }
            distances.append(total)
        }
        self.distances = distances
    }

    func length() -> Double {
        distances.last ?? 0
    }

    func isDestinationVisible() -> Bool {
        visible.last ?? false
    }

    func secondsLeft(remaining: Double) -> Double {
        length() > 0 ? seconds * remaining / length() : 0
    }

    mutating func update(location: GameMapPoint) -> GameMapProgress {
        guard points.count > 1 else {
            return GameMapProgress(hasArrived: true)
        }
        var best = nearest(location: location, from: segment, until: along + searchAheadDistance)
        if best.distance > offRouteDistance {
            let anywhere = nearest(location: location, from: 0, until: .infinity)
            if anywhere.distance < best.distance {
                best = anywhere
            }
        }
        if best.distance <= offRouteDistance {
            segment = best.segment
            along = best.along
            position = best.position
        }
        let remaining = max(length() - along, 0)
        let end = points[points.count - 1]
        return GameMapProgress(remaining: remaining,
                               offRoute: best.distance,
                               hasArrived: remaining < arrivedDistance * 3
                                   && location.distance(to: end) < arrivedDistance)
    }

    func pieces() -> [[GameMapPoint]] {
        var pieces: [[GameMapPoint]] = []
        var piece: [GameMapPoint] = []
        if let position, visible.indices.contains(segment), visible[segment] {
            piece.append(position)
        }
        for index in points.indices where position == nil || index > segment {
            if visible[index] {
                piece.append(points[index])
            } else {
                if piece.count > 1 {
                    pieces.append(piece)
                }
                piece = []
            }
        }
        if piece.count > 1 {
            pieces.append(piece)
        }
        return pieces
    }

    private func nearest(location: GameMapPoint, from first: Int, until limit: Double)
        -> (segment: Int, along: Double, distance: Double, position: GameMapPoint)
    {
        var best = (
            segment: first,
            along: distances[first],
            distance: Double.infinity,
            position: points[first]
        )
        for index in first ..< points.count - 1 {
            if distances[index] > limit {
                break
            }
            let start = points[index]
            let (endX, endY) = points[index + 1].offset(from: start)
            let (x, y) = location.offset(from: start)
            let squaredLength = endX * endX + endY * endY
            let t = squaredLength > 0 ? min(max((x * endX + y * endY) / squaredLength, 0), 1) : 0
            let distance = hypot(x - endX * t, y - endY * t)
            if distance < best.distance {
                let end = points[index + 1]
                best = (index,
                        distances[index] + (distances[index + 1] - distances[index]) * t,
                        distance,
                        GameMapPoint(latitude: start.latitude + (end.latitude - start.latitude) * t,
                                     longitude: start.longitude + (end.longitude - start.longitude) * t))
            }
        }
        return best
    }
}
