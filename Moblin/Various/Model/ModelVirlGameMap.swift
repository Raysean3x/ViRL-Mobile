import MapKit
import SwiftUI

private let routeInterval: Duration = .seconds(20)
private let offRouteSeconds = 8
private let homeMeters = 500.0
private let homeShiftMeters = 150.0

struct GameMapFound: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let address: String
    let point: GameMapPoint
}

enum GameMapMessage {
    case notFound
    case noRoute
    case badLink
}

@MainActor
class GameMapState: ObservableObject {
    @Published var found: [GameMapFound] = []
    @Published var isSearching = false
    @Published var message: GameMapMessage?
    @Published var left: String?
    @Published var waitingForHome = false
    let effect = GameMapEffect()
    let location = Location()
    var running = false
    var route: GameMapRoute?
    var routeNumber = 0
    var isRouting = false
    var latestRouting: ContinuousClock.Instant?
    var offRoute = 0
    var searchNumber = 0
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_: URLSession,
                    task _: URLSessionTask,
                    willPerformHTTPRedirection _: HTTPURLResponse,
                    newRequest _: URLRequest) async -> URLRequest?
    {
        nil
    }
}

private func followMapLink(url: URL) async -> GameMapTarget? {
    var url = url
    for _ in 0 ..< 6 {
        if let target = parseMapLink(url: url) {
            return target
        }
        guard let link = findMapLink(text: url.absoluteString) else {
            return nil
        }
        let request = URLRequest(url: link, timeoutInterval: 10)
        guard let (_, response) = try? await URLSession.shared.data(for: request, delegate: NoRedirect()),
              let next = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location"),
              let nextUrl = URL(string: next, relativeTo: link)?.absoluteURL
        else {
            return nil
        }
        url = nextUrl
    }
    return nil
}

private extension CLLocation {
    func toGameMapPoint() -> GameMapPoint {
        GameMapPoint(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}

extension Model {
    func setupGameMap() {
        gameMap.effect.setSettings(settings: database.virl.gameMap)
        setQuickButton(type: .gameMap, isOn: database.virl.gameMap.isOn)
        if database.virl.gameMap.isOn {
            startGameMap()
        }
    }

    func reloadGameMap() {
        stopGameMap()
        setupGameMap()
    }

    func toggleGameMap() {
        guard database.virl.gameMap.askedHome else {
            makeToast(title: String(localized: "Set up the game map first"),
                      subTitle: String(localized: "It's in Settings, under Video."))
            return
        }
        setGameMap(on: !database.virl.gameMap.isOn)
    }

    func setGameMap(on: Bool) {
        guard !on || allowPlus(reason: .gameMap) else {
            return
        }
        database.virl.gameMap.isOn = on
        gameMapChanged()
        if on {
            startGameMap()
        } else {
            stopGameMap()
        }
        setFilterQuickButton(type: .gameMap, on: on)
    }

    func gameMapChanged() {
        gameMap.effect.setSettings(settings: database.virl.gameMap)
    }

    func hideGameMapAroundHere() {
        gameMap.waitingForHome = true
        updateGameMap()
    }

    func updateGameMap() {
        guard gameMap.running else {
            return
        }
        let location = gameMap.location.getLatestKnownLocation()
        guard let location, location.horizontalAccuracy >= 0, location.horizontalAccuracy < 100,
              abs(location.timestamp.timeIntervalSinceNow) < 600
        else {
            gameMap.effect.add(place: nil)
            return
        }
        if gameMap.waitingForHome {
            gameMap.waitingForHome = false
            addGameMapHome(location: location)
        }
        if isLocationInPrivacyRegion(location: location) {
            gameMap.effect.add(place: nil)
        } else {
            gameMap.effect.add(place: GameMapPlace(point: location.toGameMapPoint(),
                                                   course: location.course,
                                                   speed: location.speed))
        }
        updateGameMapRoute(location: location)
    }

    func findGameMapDestination(text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        gameMap.searchNumber += 1
        gameMap.found = []
        gameMap.message = nil
        gameMap.isSearching = !text.isEmpty
        guard !text.isEmpty else {
            return
        }
        let number = gameMap.searchNumber
        guard text.lowercased().contains("https://") else {
            searchGameMap(text: text, number: number)
            return
        }
        guard let link = findMapLink(text: text) else {
            finishGameMapSearch(number: number, found: [], message: .badLink)
            return
        }
        Task { @MainActor in
            let target = await followMapLink(url: link)
            guard number == gameMap.searchNumber else {
                return
            }
            switch target {
            case let .point(point):
                finishGameMapSearch(number: number, found: [], message: nil)
                setGameMapDestination(name: String(localized: "Place from your link"), point: point)
            case let .search(text):
                searchGameMap(text: text, number: number)
            case nil:
                finishGameMapSearch(number: number, found: [], message: .badLink)
            }
        }
    }

    func setGameMapDestination(name: String, point: GameMapPoint) {
        gameMap.found = []
        gameMap.message = nil
        database.virl.gameMap.destination = SettingsVirlGameMapDestination(name: name, point: point)
        restartGameMapRoute()
    }

    func clearGameMapDestination() {
        database.virl.gameMap.destination = nil
        restartGameMapRoute()
    }

    func restartGameMapRoute() {
        gameMap.routeNumber += 1
        gameMap.isRouting = false
        gameMap.latestRouting = nil
        setGameMapRoute(route: nil)
        updateGameMap()
    }

    private func startGameMap() {
        guard !gameMap.running else {
            return
        }
        gameMap.running = true
        gameMap.location.start(accuracy: .best, distanceFilter: .none) { _ in }
    }

    private func stopGameMap() {
        guard gameMap.running else {
            return
        }
        gameMap.running = false
        gameMap.waitingForHome = false
        gameMap.location.stop()
        gameMap.effect.reset()
        restartGameMapRoute()
    }

    private func addGameMapHome(location: CLLocation) {
        guard !isLocationInPrivacyRegion(location: location) else {
            makeToast(title: String(localized: "The map already hides around here"))
            return
        }
        let angle = Double.random(in: 0 ..< 2 * .pi)
        let shift = Double.random(in: 0 ... homeShiftMeters)
        let center = location.coordinate.translateMeters(x: cos(angle) * shift, y: sin(angle) * shift)
        let region = SettingsPrivacyRegion()
        region.latitude = center.latitude
        region.longitude = center.longitude
        region.latitudeDelta = 360 * homeMeters * 2 / 40_075_000
        region.longitudeDelta = region.latitudeDelta / max(cos(center.latitude * .pi / 180), 0.01)
        database.location.privacyRegions.append(region)
        gameMap.effect.reset()
        restartGameMapRoute()
        makeToast(title: String(localized: "The map hides around here now"))
    }

    private func setGameMapRoute(route: GameMapRoute?) {
        gameMap.route = route
        gameMap.offRoute = 0
        gameMap.left = nil
        gameMap.effect.setRoute(route: route)
    }

    private func updateGameMapRoute(location: CLLocation) {
        guard let destination = database.virl.gameMap.destination else {
            return
        }
        guard let progress = gameMap.route?.update(location: location.toGameMapPoint()),
              let route = gameMap.route
        else {
            calculateGameMapRoute(from: location, to: destination)
            return
        }
        if progress.hasArrived {
            clearGameMapDestination()
            makeToast(title: String(localized: "You're there"), subTitle: destination.name)
            return
        }
        let minutes = Int((route.secondsLeft(remaining: progress.remaining) / 60).rounded(.up))
        let left = String(localized: "\(format(distance: progress.remaining)) left, about \(minutes) min")
        if gameMap.left != left {
            gameMap.left = left
        }
        gameMap.offRoute = progress.isOffRoute(accuracy: location.horizontalAccuracy) ? gameMap
            .offRoute + 1 : 0
        if gameMap.offRoute >= offRouteSeconds {
            calculateGameMapRoute(from: location, to: destination)
        }
    }

    private func calculateGameMapRoute(from: CLLocation, to: SettingsVirlGameMapDestination) {
        let now = ContinuousClock.now
        guard !gameMap.isRouting,
              gameMap.latestRouting.map({ $0.duration(to: now) > routeInterval }) ?? true
        else {
            return
        }
        gameMap.latestRouting = now
        gameMap.isRouting = true
        let number = gameMap.routeNumber
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: from.coordinate))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(
            latitude: to.point.latitude,
            longitude: to.point.longitude
        )))
        let travel: NavigationTransportType = switch database.virl.gameMap.travel {
        case .walking:
            .walking
        case .cycling:
            .cycling
        case .driving:
            .automobile
        }
        request.transportType = travel.toSystem()
        MKDirections(request: request).calculate { response, _ in
            var points: [GameMapPoint] = []
            var seconds = 0.0
            if let route = response?.routes.first {
                let coordinates = route.polyline.points()
                for index in 0 ..< route.polyline.pointCount {
                    let coordinate = coordinates[index].coordinate
                    points.append(GameMapPoint(latitude: coordinate.latitude,
                                               longitude: coordinate.longitude))
                }
                seconds = route.expectedTravelTime
            }
            let foundPoints = points
            let foundSeconds = seconds
            DispatchQueue.main.async {
                self.finishGameMapRoute(points: foundPoints, seconds: foundSeconds, number: number)
            }
        }
    }

    private func finishGameMapRoute(points: [GameMapPoint], seconds: Double, number: Int) {
        guard number == gameMap.routeNumber else {
            return
        }
        gameMap.isRouting = false
        guard points.count > 1 else {
            if gameMap.route == nil {
                gameMap.message = .noRoute
            }
            return
        }
        gameMap.message = nil
        setGameMapRoute(route: GameMapRoute(points: points, seconds: seconds) { point in
            isLocationInPrivacyRegion(location: CLLocation(latitude: point.latitude,
                                                           longitude: point.longitude))
        })
    }

    private func searchGameMap(text: String, number: Int) {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        if let location = gameMap.location.getLatestKnownLocation() {
            request.region = MKCoordinateRegion(center: location.coordinate,
                                                latitudinalMeters: 30000,
                                                longitudinalMeters: 30000)
        }
        MKLocalSearch(request: request).start { response, _ in
            let found = (response?.mapItems ?? []).prefix(8).map { item in
                GameMapFound(name: item.name ?? text,
                             address: item.placemark.title ?? "",
                             point: GameMapPoint(latitude: item.placemark.coordinate.latitude,
                                                 longitude: item.placemark.coordinate.longitude))
            }
            DispatchQueue.main.async {
                self.finishGameMapSearch(number: number,
                                         found: found,
                                         message: found.isEmpty ? .notFound : nil)
            }
        }
    }

    private func finishGameMapSearch(number: Int, found: [GameMapFound], message: GameMapMessage?) {
        guard number == gameMap.searchNumber else {
            return
        }
        gameMap.isSearching = false
        gameMap.found = found
        gameMap.message = message
    }
}
