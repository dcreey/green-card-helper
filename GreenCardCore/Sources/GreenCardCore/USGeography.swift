import Foundation

enum PlaceRegion: String, Codable, Hashable { case unitedStates, abroad, uncertain }

/// On-device US outline per INA 101(a)(38) (excludes American Samoa & minor outlying islands; see DECISIONS.md #24, #30).
enum USGeography {
    static let borderMarginKm = 1.5
    static let waterBorderMarginKm = 5.0
    static let nearBorderKm = 50.0
    static let maxAccuracyKm = 50.0

    enum EdgeKind {
        case sea, border, waterBorder
        var marginKm: Double { self == .border ? borderMarginKm : self == .waterBorder ? waterBorderMarginKm : -.infinity }
    }

    struct Vertex {
        let lat, lon: Double
        let edge: EdgeKind
    }

    struct Classification: Equatable {
        var region: PlaceRegion
        var nearBorder: Bool
    }

    static func classify(latitude: Double, longitude: Double, accuracyMeters: Double = 0) -> Classification {
        // CoreLocation uses negative horizontalAccuracy for invalid fixes; never coerce negative or NaN to 0.
        let accKm = accuracyMeters / 1000
        guard accuracyMeters.isFinite, accuracyMeters >= 0, accKm <= maxAccuracyKm,
              latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude), (-180...180).contains(longitude) else {
            return Classification(region: .uncertain, nearBorder: true)
        }
        var inside = false, nearest = Double.infinity, nearestBeyondMargin = Double.infinity
        for poly in polygons {
            if contains(poly, lat: latitude, lon: longitude) { inside = true }
            let d = borderDistanceKm(poly, lat: latitude, lon: longitude)
            nearest = Swift.min(nearest, d.raw)
            nearestBeyondMargin = Swift.min(nearestBeyondMargin, d.beyondMargin)
        }
        if nearestBeyondMargin < accKm { return Classification(region: .uncertain, nearBorder: true) }
        return Classification(region: inside ? .unitedStates : .abroad, nearBorder: nearest < nearBorderKm)
    }

    static func contains(_ poly: [Vertex], lat: Double, lon: Double) -> Bool {
        var inside = false, j = poly.count - 1
        for i in 0..<poly.count {
            let a = poly[i], b = poly[j]
            if (a.lat > lat) != (b.lat > lat), lon < a.lon + (lat - a.lat) / (b.lat - a.lat) * (b.lon - a.lon) {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    static func borderDistanceKm(_ poly: [Vertex], lat: Double, lon: Double) -> (raw: Double, beyondMargin: Double) {
        var raw = Double.infinity, beyond = Double.infinity
        let kmLat = 111.2, kmLon = 111.2 * cos(lat * .pi / 180)
        for i in 0..<poly.count where poly[i].edge != .sea {
            let a = poly[i], b = poly[(i + 1) % poly.count]
            let ax = (a.lon - lon) * kmLon, ay = (a.lat - lat) * kmLat
            let dx = (b.lon - lon) * kmLon - ax, dy = (b.lat - lat) * kmLat - ay
            let len2 = dx * dx + dy * dy
            let t = len2 == 0 ? 0 : Swift.max(0, Swift.min(1, -(ax * dx + ay * dy) / len2))
            let d = hypot(ax + t * dx, ay + t * dy)
            raw = Swift.min(raw, d)
            beyond = Swift.min(beyond, d - a.edge.marginKm)
        }
        return (raw, beyond)
    }

    private static func w(_ lat: Double, _ lon: Double) -> Vertex { Vertex(lat: lat, lon: lon, edge: .waterBorder) }
    private static func b(_ lat: Double, _ lon: Double) -> Vertex { Vertex(lat: lat, lon: lon, edge: .border) }
    private static func s(_ lat: Double, _ lon: Double) -> Vertex { Vertex(lat: lat, lon: lon, edge: .sea) }
    private static func box(_ south: Double, _ west: Double, _ north: Double, _ east: Double) -> [Vertex] {
        [s(south, west), s(south, east), s(north, east), s(north, west)]
    }
    private static func line(_ flat: [Double], then: EdgeKind) -> [Vertex] {
        stride(from: 0, to: flat.count, by: 2).map { Vertex(lat: flat[$0], lon: flat[$0 + 1], edge: $0 + 2 < flat.count ? .border : then) }
    }

    static let polygons: [[Vertex]] = [lower48, alaska,
        box(51.0, 172.0, 53.3, 180.0),          // Western Aleutians
        box(18.5, -160.6, 22.5, -154.5),        // Hawaii
        box(17.85, -68.0, 18.6, -65.2),         // Puerto Rico
        box(18.28, -65.1, 18.40, -64.83),       // St. Thomas
        box(18.30, -64.80, 18.37, -64.66),      // St. John
        box(17.66, -64.92, 17.80, -64.55),      // St. Croix
        box(13.2, 144.6, 13.7, 145.0),          // Guam
        box(14.05, 144.8, 20.6, 146.1)]         // Northern Mariana Islands

    static let lower48: [Vertex] = [
        s(32.5, -117.5), s(32.5, -119.5), s(34.0, -121.5), s(40.0, -125.5), s(46.0, -125.0), s(48.3, -125.0),
        w(48.49, -124.73), w(48.29, -124.0), w(48.25, -123.55), w(48.3, -123.25), w(48.45, -123.22), w(48.66, -123.25),
        w(48.78, -123.0), b(49.0, -123.32)]
        + line(USBorderData.canadaLower48, then: .waterBorder) + [
        w(45.07, -67.08), w(44.9, -67.0), w(44.81, -66.98), w(44.6, -67.05),
        s(44.2, -67.6), s(43.5, -68.6), s(42.0, -69.5), s(41.2, -69.7), s(40.8, -71.5), s(40.3, -73.5), s(38.5, -74.3),
        s(35.2, -75.2), s(33.5, -77.8), s(32.0, -80.2), s(30.5, -81.0), s(28.5, -80.2), s(27.0, -79.8), s(26.0, -79.85),
        s(25.3, -80.05), s(24.7, -80.5), s(24.4, -81.5), s(24.45, -82.0), s(24.5, -83.1),
        s(25.5, -87.0), s(26.0, -93.0), w(25.95, -96.5)]
        + line(USBorderData.mexico, then: .waterBorder)

    static let alaska: [Vertex] = line(USBorderData.canadaAlaska, then: .waterBorder) + [
        w(55.3, -130.1), w(54.72, -130.65), w(54.55, -132.7),
        s(54.4, -133.5), s(56.0, -136.0), s(58.0, -137.5), s(59.3, -141.0), s(59.5, -147.0), s(58.3, -151.0), s(56.0, -155.5),
        s(55.0, -159.0), s(53.5, -164.0), s(51.5, -170.0), s(51.2, -176.0), s(51.0, -180.0),
        w(60.0, -180.0), w(62.0, -175.0), w(63.8, -172.3), w(64.9, -169.9), w(65.7, -168.97), s(72.0, -168.97), s(72.0, -141.0)
    ]
}
