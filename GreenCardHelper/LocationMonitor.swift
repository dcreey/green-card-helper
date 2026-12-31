import CoreLocation
import Foundation

/// Optional on-device location monitor (low-power services only; coordinates are classified and rounded immediately).
@MainActor
final class LocationMonitor: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationMonitor()

    private let manager = CLLocationManager()
    @Published private(set) var authorization: CLAuthorizationStatus

    override init() {
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func apply(mode: LocationMode) {
        if mode != .background {
            manager.stopMonitoringSignificantLocationChanges()
            manager.stopMonitoringVisits()
        }
        switch mode {
        case .off:
            break
        case .whenInUse:
            if authorization == .notDetermined { manager.requestWhenInUseAuthorization() } else { refresh() }
        case .background:
            if authorization == .notDetermined || authorization == .authorizedWhenInUse { manager.requestAlwaysAuthorization() }
            if authorization == .authorizedAlways && CLLocationManager.significantLocationChangeMonitoringAvailable() {
                manager.startMonitoringSignificantLocationChanges()
                manager.startMonitoringVisits()
            }
            refresh()
        }
    }

    func refresh() {
        guard Store.shared.location.mode != .off,
              authorization == .authorizedWhenInUse || authorization == .authorizedAlways else { return }
        manager.requestLocation()
    }

    private func record(_ coord: CLLocationCoordinate2D, accuracy: Double, at date: Date) {
        guard accuracy >= 0 else { return }
        let c = USGeography.classify(latitude: coord.latitude, longitude: coord.longitude, accuracyMeters: accuracy)
        let place = c.region == .unitedStates ? CoarsePlace(latitude: coord.latitude, longitude: coord.longitude) : nil
        Store.shared.receive(QueuedFix(day: CivilDate(date, in: .current), region: c.region, nearBorder: c.nearBorder, place: place, at: date))
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            authorization = manager.authorizationStatus
            apply(mode: Store.shared.location.mode)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            for l in locations { record(l.coordinate, accuracy: l.horizontalAccuracy, at: l.timestamp) }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        MainActor.assumeIsolated {
            if visit.arrivalDate != .distantPast { record(visit.coordinate, accuracy: visit.horizontalAccuracy, at: visit.arrivalDate) }
            if visit.departureDate != .distantFuture { record(visit.coordinate, accuracy: visit.horizontalAccuracy, at: visit.departureDate) }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
