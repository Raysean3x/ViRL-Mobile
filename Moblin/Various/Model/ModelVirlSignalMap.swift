import CoreLocation
import SwiftUI

private let sampleInterval: Duration = .seconds(5)
private let saveInterval: Duration = .seconds(60)
private let aheadInterval: Duration = .seconds(300)
private let goodBitrate: Int64 = 3_000_000

@MainActor
class SignalMapProvider: ObservableObject {
    @Published var spots: [SignalMapSpot] = []
    let location = Location()
    var map = SignalMap()
    var loaded = false
    var running = false
    var wasConnected = false
    var latestSample: ContinuousClock.Instant?
    var latestSave: ContinuousClock.Instant?
    var latestAhead: ContinuousClock.Instant?
}

private func signalMapUrl() -> URL {
    URL.applicationSupportDirectory.appending(component: "signal-map.json")
}

extension Model {
    func loadSignalMap() {
        guard !signalMap.loaded else {
            return
        }
        signalMap.loaded = true
        if let data = try? Data(contentsOf: signalMapUrl()),
           let map = try? JSONDecoder().decode(SignalMap.self, from: data)
        {
            signalMap.map = map
        }
    }

    private func saveSignalMap() {
        guard let data = try? JSONEncoder().encode(signalMap.map) else {
            return
        }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory,
                                                 withIntermediateDirectories: true)
        try? data.write(to: signalMapUrl(), options: [.atomic, .completeFileProtectionUnlessOpen])
    }

    func clearSignalMap() {
        signalMap.loaded = true
        signalMap.map = SignalMap()
        signalMap.spots = []
        try? FileManager.default.removeItem(at: signalMapUrl())
    }

    func updateSignalMapSpots() {
        loadSignalMap()
        signalMap.spots = signalMap.map.spots(maximum: 1500)
    }

    func signalMapChanged() {
        if database.virl.signalMap {
            signalMap.location.requestAuthorization()
        }
        updateSignalMap(speed: nil)
    }

    private func isStreamingAtHome() -> Bool {
        guard let host = URL(string: stream.url)?.host else {
            return false
        }
        return isPrivateIpv4(host: host)
    }

    func updateSignalMap(speed: Int64?) {
        guard database.virl.signalMap, isLive, !isStreamingAtHome() else {
            stopSignalMap()
            return
        }
        if !signalMap.running {
            loadSignalMap()
            signalMap.running = true
            signalMap.wasConnected = false
            signalMap.location.start(accuracy: .nearestTenMeters, distanceFilter: .tenMeters) { _ in }
        }
        let now = ContinuousClock.now
        if let latestSample = signalMap.latestSample, latestSample.duration(to: now) < sampleInterval {
            return
        }
        signalMap.latestSample = now
        let isConnected = streamState == .connected
        signalMap.wasConnected = signalMap.wasConnected || isConnected
        guard let speed, signalMap.wasConnected,
              let location = signalMap.location.getLatestKnownLocation(),
              location.horizontalAccuracy >= 0, location.horizontalAccuracy < 60,
              abs(location.timestamp.timeIntervalSinceNow) < 120,
              !isLocationInPrivacyRegion(location: location)
        else {
            return
        }
        let target = max(min(goodBitrate, Int64(stream.bitrate)), 1)
        let quality = isConnected ? min(Double(speed) / Double(target), 1) : 0
        signalMap.map.add(latitude: location.coordinate.latitude,
                          longitude: location.coordinate.longitude,
                          quality: quality,
                          time: Date().timeIntervalSince1970)
        warnAboutSignalAhead(location: location, quality: quality, now: now)
        if signalMap.latestSave.map({ $0.duration(to: now) > saveInterval }) ?? true {
            signalMap.latestSave = now
            saveSignalMap()
        }
    }

    private func warnAboutSignalAhead(location: CLLocation, quality: Double, now: ContinuousClock.Instant) {
        guard database.virl.signalMapWarnings, quality >= 0.6, location.speed > 0.7, location.course >= 0,
              signalMap.latestAhead.map({ $0.duration(to: now) > aheadInterval }) ?? true,
              signalMap.map.isWeakAhead(latitude: location.coordinate.latitude,
                                        longitude: location.coordinate.longitude,
                                        course: location.course)
        else {
            return
        }
        signalMap.latestAhead = now
        makeWarningToast(title: String(localized: "Weak signal ahead"),
                         subTitle: String(localized: "You lost quality here before."),
                         vibrate: true)
    }

    private func stopSignalMap() {
        guard signalMap.running else {
            return
        }
        signalMap.running = false
        signalMap.latestSample = nil
        signalMap.location.stop()
        saveSignalMap()
    }
}
