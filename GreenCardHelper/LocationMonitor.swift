import CoreLocation
import Foundation

/// The only code that touches the phone's location. Off unless the person turns it on (Trips → Find trips automatically).
///
/// - "When I open the app" (While Using): one low-accuracy reading each time the app comes to the front.
/// - "Also in the background" (Always): the significant-change service and visit monitoring, the two low-power services
///   that wake the app only after a big move or a stay somewhere. No continuous GPS, no `location` background mode.
///
/// Each reading is reduced on the spot to its calendar day, "US / abroad / uncertain" (decided offline by `USGeography`)
/// and, in the US, a place rounded to about 1 km. The coordinates themselves are never stored or sent anywhere.
@MainActor
final class LocationMonitor: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationMonitor()

    private let manager = CLLocationManager()
    @Published private(set) var authorization: CLAuthorizationStatus
    @Published private(set) var preciseOff = false

    override init() {
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        // Country and a 25 km "new place" check need no more than this.
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        preciseOff = manager.accuracyAuthorization == .reducedAccuracy
    }

    /// Called at launch (also when iOS relaunches the app in the background for a location event) and whenever the mode
    /// changes. Monitoring must be restarted at each launch for iOS to keep delivering events.
    func apply(mode: LocationMode) {
        switch mode {
        case .off:
            manager.stopMonitoringSignificantLocationChanges()
            manager.stopMonitoringVisits()
        case .whenInUse:
            manager.stopMonitoringSignificantLocationChanges()
            manager.stopMonitoringVisits()
            if authorization == .notDetermined { manager.requestWhenInUseAuthorization() } else { refresh() }
        case .background:
            switch authorization {
            case .notDetermined, .authorizedWhenInUse: manager.requestAlwaysAuthorization()
            default: break
            }
            if authorization == .authorizedAlways && CLLocationManager.significantLocationChangeMonitoringAvailable() {
                manager.startMonitoringSignificantLocationChanges()
                manager.startMonitoringVisits()
            }
            refresh()
        }
    }

    /// One reading now, if allowed (each time the app comes to the front).
    func refresh() {
        guard Store.shared.location.mode != .off else { return }
        if authorization == .authorizedWhenInUse || authorization == .authorizedAlways { manager.requestLocation() }
    }

    private func record(latitude: Double, longitude: Double, accuracy: Double, at date: Date) {
        guard accuracy >= 0 else { return }
        let c = USGeography.classify(latitude: latitude, longitude: longitude, accuracyMeters: accuracy)
        // The day is fixed now, in the zone the phone is in now (see LocationFix).
        let day = CivilDate(date, in: .current)
        let place = c.region == .unitedStates ? CoarsePlace(latitude: latitude, longitude: longitude) : nil
        Store.shared.receive(QueuedFix(day: day, region: c.region, nearBorder: c.nearBorder, place: place, at: date))
    }

    // MARK: CLLocationManagerDelegate (called on the main thread: the manager was created there)

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            authorization = manager.authorizationStatus
            preciseOff = manager.accuracyAuthorization == .reducedAccuracy
            apply(mode: Store.shared.location.mode)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            for l in locations {
                record(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude, accuracy: l.horizontalAccuracy, at: l.timestamp)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        MainActor.assumeIsolated {
            // A visit says the phone was at this place from arrival to departure; record both days when known.
            let lat = visit.coordinate.latitude, lon = visit.coordinate.longitude, acc = visit.horizontalAccuracy
            if visit.arrivalDate != .distantPast { record(latitude: lat, longitude: lon, accuracy: acc, at: visit.arrivalDate) }
            if visit.departureDate != .distantFuture { record(latitude: lat, longitude: lon, accuracy: acc, at: visit.departureDate) }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // No reading this time (no signal, or permission withdrawn). Nothing to do: the next one will come.
    }
}
