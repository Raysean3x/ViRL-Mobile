import CoreLocation
import Foundation

private class BackgroundActivity {
    private var backgroundSession: Any?

    func start() {
        guard backgroundSession == nil else {
            return
        }
        if #available(iOS 17.0, *) {
            backgroundSession = CLBackgroundActivitySession()
        }
    }

    func stop() {
        if #available(iOS 17.0, *), let session = backgroundSession as? CLBackgroundActivitySession {
            session.invalidate()
        }
        backgroundSession = nil
    }
}

func endLeftoverBackgroundLocation() {
    if #available(iOS 17.0, *) {
        CLBackgroundActivitySession().invalidate()
    }
}

@MainActor
class Location: NSObject, ObservableObject {
    @Published var isDenied = false
    private var manager = CLLocationManager()
    private var onUpdate: ((CLLocation) -> Void)?
    private var latestLocation: CLLocation?
    private var backgroundActivity = BackgroundActivity()
    private var isStarted = false
    private var isInBackground = false
    private var keepsRunning = false

    func start(accuracy: SettingsLocationDesiredAccuracy,
               distanceFilter: SettingsLocationDistanceFilter,
               onUpdate: @escaping (CLLocation) -> Void)
    {
        logger.debug("location: Start with accuracy \(accuracy) and distance filter \(distanceFilter)")
        self.onUpdate = onUpdate
        manager.delegate = self
        switch accuracy {
        case .best:
            manager.desiredAccuracy = kCLLocationAccuracyBest
        case .nearestTenMeters:
            manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        case .hundredMeters:
            manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        }
        switch distanceFilter {
        case .none:
            manager.distanceFilter = kCLDistanceFilterNone
        case .oneMeter:
            manager.distanceFilter = 1
        case .threeMeters:
            manager.distanceFilter = 3
        case .fiveMeters:
            manager.distanceFilter = 5
        case .tenMeters:
            manager.distanceFilter = 10
        case .twentyMeters:
            manager.distanceFilter = 20
        case .fiftyMeters:
            manager.distanceFilter = 50
        case .hundredMeters:
            manager.distanceFilter = 100
        case .twoHundredMeters:
            manager.distanceFilter = 200
        }
        manager.requestWhenInUseAuthorization()
        isStarted = true
        update()
    }

    func setBackground(isInBackground: Bool, keepsRunning: Bool) {
        guard isInBackground != self.isInBackground || keepsRunning != self.keepsRunning else {
            return
        }
        self.isInBackground = isInBackground
        self.keepsRunning = keepsRunning
        update()
    }

    private func update() {
        if isStarted, keepsRunning {
            backgroundActivity.start()
        } else {
            backgroundActivity.stop()
        }
        if isStarted, keepsRunning || !isInBackground {
            manager.startUpdatingLocation()
        } else {
            manager.stopUpdatingLocation()
        }
    }

    func requestAuthorization() {
        manager.delegate = self
        manager.requestWhenInUseAuthorization()
    }

    func stop() {
        logger.debug("location: Stop")
        onUpdate = nil
        isStarted = false
        update()
    }

    func status() -> String {
        guard let latestLocation else {
            return ""
        }
        return format(speed: latestLocation.speed)
    }

    func getLatestKnownLocation() -> CLLocation? {
        latestLocation
    }
}

extension Location: @MainActor CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        logger.debug("location: Auth did change \(manager.authorizationStatus)")
        switch manager.authorizationStatus {
        case .denied, .restricted:
            isDenied = true
        default:
            isDenied = false
        }
    }

    func locationManager(_: CLLocationManager, didFailWithError error: any Error) {
        logger.info("location: Error \(error)")
    }

    func locationManager(_: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for location in locations {
            latestLocation = location
            onUpdate?(location)
        }
    }
}
