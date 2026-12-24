import Foundation

/// Where a location is, for counting days abroad: decided on the phone from built-in outlines, never by sending
/// coordinates anywhere.
enum PlaceRegion: String, Codable, Hashable {
    case unitedStates, abroad
    /// Too close to a border (or too imprecise a fix) to say. Never changes the "in the US / abroad" state.
    case uncertain
}

/// An outline of the United States as INA 101(a)(38) (8 U.S.C. 1101(a)(38)) defines it "in a geographical sense":
/// the continental United States, Alaska, Hawaii, Puerto Rico, Guam, the US Virgin Islands and the Northern Mariana Islands.
/// American Samoa and the minor outlying islands (Midway, Wake…) are **not** in that list, so the app treats them as abroad.
///
/// Land and lake borders with Canada and Mexico come from Natural Earth 1:10m (public domain), generated into
/// `USBorderData.swift` by `tools/make_us_borders.py`, with the straight treaty lines (49th parallel, 141st meridian, the
/// Mexico land lines) snapped onto their exact positions. Natural Earth is about 1 km accurate along rivers and lakes, so
/// within `borderMarginKm` of those borders a fix is `.uncertain`. Sea boundaries (Juan de Fuca and Haro Straits,
/// Passamaquoddy Bay, the Gulf and Pacific ends of the Mexico border, Portland Canal, the Bering Strait) are typed in coarsely
/// and get the wider `waterBorderMarginKm`. Coasts are drawn well offshore, so harbours and beaches count as the US and never
/// make a place uncertain. See DECISIONS.md #24 and #30.
enum USGeography {
    /// Within this distance of a land, river or lake border (Natural Earth), a fix is `.uncertain`.
    static let borderMarginKm = 1.5
    /// Within this distance of a typed-in sea boundary, a fix is `.uncertain`.
    static let waterBorderMarginKm = 5.0
    /// Fixes within this distance of a border need a second fix in the same country before a trip opens or closes.
    static let nearBorderKm = 50.0
    /// Fixes less precise than this are ignored.
    static let maxAccuracyKm = 50.0

    enum EdgeKind { case sea, border, waterBorder }

    struct Vertex {
        let lat: Double, lon: Double
        /// What the edge from this vertex to the next one is.
        let edge: EdgeKind
        var border: Bool { edge != .sea }
    }

    struct Classification: Equatable {
        var region: PlaceRegion
        /// Within `nearBorderKm` of a border.
        var nearBorder: Bool
    }

    static func classify(latitude: Double, longitude: Double, accuracyMeters: Double = 0) -> Classification {
        let accKm = Swift.max(0, accuracyMeters) / 1000
        guard accKm <= maxAccuracyKm, (-90...90).contains(latitude), (-180...180).contains(longitude) else {
            return Classification(region: .uncertain, nearBorder: true)
        }
        var inside = false
        var nearest = Double.infinity, nearestBeyondMargin = Double.infinity
        for poly in polygons {
            if contains(poly, lat: latitude, lon: longitude) { inside = true }
            let d = borderDistanceKm(poly, lat: latitude, lon: longitude)
            nearest = Swift.min(nearest, d.raw)
            nearestBeyondMargin = Swift.min(nearestBeyondMargin, d.beyondMargin)
        }
        let near = nearest < nearBorderKm
        if nearestBeyondMargin < accKm { return Classification(region: .uncertain, nearBorder: true) }
        return Classification(region: inside ? .unitedStates : .abroad, nearBorder: near)
    }

    // MARK: geometry (plain latitude/longitude; no CoreLocation so `swift test` covers it)

    static func contains(_ poly: [Vertex], lat: Double, lon: Double) -> Bool {
        var inside = false
        var j = poly.count - 1
        for i in 0..<poly.count {
            let a = poly[i], b = poly[j]
            if (a.lat > lat) != (b.lat > lat) {
                let x = a.lon + (lat - a.lat) / (b.lat - a.lat) * (b.lon - a.lon)
                if lon < x { inside.toggle() }
            }
            j = i
        }
        return inside
    }

    static func margin(_ kind: EdgeKind) -> Double {
        switch kind {
        case .sea: return -.infinity
        case .border: return borderMarginKm
        case .waterBorder: return waterBorderMarginKm
        }
    }

    /// Distance in km to the nearest border edge of `poly` (`raw`), and the smallest distance less that edge's margin
    /// (`beyondMargin`; below zero means inside a margin). Both infinity if it has no border.
    static func borderDistanceKm(_ poly: [Vertex], lat: Double, lon: Double) -> (raw: Double, beyondMargin: Double) {
        var raw = Double.infinity, beyond = Double.infinity
        let kmLat = 111.2, kmLon = 111.2 * cos(lat * .pi / 180)
        for i in 0..<poly.count where poly[i].border {
            let a = poly[i], b = poly[(i + 1) % poly.count]
            // Local flat projection around the point: fine for the short distances that matter here.
            let ax = (a.lon - lon) * kmLon, ay = (a.lat - lat) * kmLat
            let bx = (b.lon - lon) * kmLon, by = (b.lat - lat) * kmLat
            let dx = bx - ax, dy = by - ay
            let len2 = dx * dx + dy * dy
            let t = len2 == 0 ? 0 : Swift.max(0, Swift.min(1, -(ax * dx + ay * dy) / len2))
            let px = ax + t * dx, py = ay + t * dy
            let d = (px * px + py * py).squareRoot()
            raw = Swift.min(raw, d)
            beyond = Swift.min(beyond, d - margin(a.edge))
        }
        return (raw, beyond)
    }

    // MARK: outlines

    private static func w(_ lat: Double, _ lon: Double) -> Vertex { Vertex(lat: lat, lon: lon, edge: .waterBorder) }
    private static func b(_ lat: Double, _ lon: Double) -> Vertex { Vertex(lat: lat, lon: lon, edge: .border) }
    private static func s(_ lat: Double, _ lon: Double) -> Vertex { Vertex(lat: lat, lon: lon, edge: .sea) }
    private static func box(_ south: Double, _ west: Double, _ north: Double, _ east: Double) -> [Vertex] {
        [s(south, west), s(south, east), s(north, east), s(north, west)]
    }
    /// A generated border line (latitude, longitude pairs); `then` is the kind of edge from its last point onwards.
    private static func line(_ flat: [Double], then: EdgeKind) -> [Vertex] {
        stride(from: 0, to: flat.count, by: 2).map { i in
            Vertex(lat: flat[i], lon: flat[i + 1], edge: i + 2 < flat.count ? .border : then)
        }
    }

    static let polygons: [[Vertex]] = [lower48, alaska,
        box(51.0, 172.0, 53.3, 180.0),          // Western Aleutians (west of 180°)
        box(18.5, -160.6, 22.5, -154.5),        // Hawaii (main islands)
        box(17.85, -68.0, 18.6, -65.2),         // Puerto Rico, Vieques, Culebra, Mona
        box(18.28, -65.1, 18.40, -64.83),       // St. Thomas
        box(18.30, -64.80, 18.37, -64.66),      // St. John (Tortola and Jost Van Dyke, British, are just outside)
        box(17.66, -64.92, 17.80, -64.55),      // St. Croix
        box(13.2, 144.6, 13.7, 145.0),          // Guam
        box(14.05, 144.8, 20.6, 146.1)]         // Northern Mariana Islands

    /// The 48 contiguous states and DC. From the Pacific end of the Mexico border, north along the coast, east along the
    /// Canada border, south along the Atlantic, west across the Gulf, and back along the Mexico border.
    static let lower48: [Vertex] = [
        // Pacific coast, offshore, from the sea boundary with Mexico
        s(32.5, -117.5), s(32.5, -119.5), s(34.0, -121.5), s(40.0, -125.5), s(46.0, -125.0), s(48.3, -125.0),
        // Strait of Juan de Fuca, Haro Strait, Boundary Pass (sea boundary, typed in), then the 49th parallel to Boundary Bay
        w(48.49, -124.73), w(48.29, -124.0), w(48.25, -123.55), w(48.3, -123.25), w(48.45, -123.22), w(48.66, -123.25),
        w(48.78, -123.0), b(49.0, -123.32)]
        // Land and lake border to the St. Croix River above Calais (Natural Earth)
        + line(USBorderData.canadaLower48, then: .waterBorder) + [
        // Lower St. Croix River, Passamaquoddy Bay, Grand Manan Channel (typed in)
        w(45.07, -67.08), w(44.9, -67.0), w(44.81, -66.98), w(44.6, -67.05),
        // Atlantic coast, offshore (west of Grand Manan, the Bahamas and north of Cuba)
        s(44.2, -67.6), s(43.5, -68.6), s(42.0, -69.5), s(41.2, -69.7), s(40.8, -71.5), s(40.3, -73.5), s(38.5, -74.3),
        s(35.2, -75.2), s(33.5, -77.8), s(32.0, -80.2), s(30.5, -81.0), s(28.5, -80.2), s(27.0, -79.8), s(26.0, -79.85),
        s(25.3, -80.05), s(24.7, -80.5), s(24.4, -81.5), s(24.45, -82.0), s(24.5, -83.1),
        // Gulf of Mexico, then the sea boundary to the mouth of the Rio Grande
        s(25.5, -87.0), s(26.0, -93.0), w(25.95, -96.5)]
        // Rio Grande and the land boundary lines to the Pacific (Natural Earth, treaty lines snapped)
        + line(USBorderData.mexico, then: .waterBorder)

    /// Alaska east of 180°: the 141st meridian and the panhandle border, Portland Canal and Dixon Entrance, offshore around
    /// the Gulf of Alaska and the Aleutians, and the 1867 line through the Bering Strait.
    static let alaska: [Vertex] = line(USBorderData.canadaAlaska, then: .waterBorder) + [
        w(55.3, -130.1), w(54.72, -130.65), w(54.55, -132.7),
        s(54.4, -133.5), s(56.0, -136.0), s(58.0, -137.5), s(59.3, -141.0), s(59.5, -147.0), s(58.3, -151.0), s(56.0, -155.5),
        s(55.0, -159.0), s(53.5, -164.0), s(51.5, -170.0), s(51.2, -176.0), s(51.0, -180.0),
        w(60.0, -180.0), w(62.0, -175.0), w(63.8, -172.3), w(64.9, -169.9), w(65.7, -168.97), s(72.0, -168.97), s(72.0, -141.0)
    ]
}
