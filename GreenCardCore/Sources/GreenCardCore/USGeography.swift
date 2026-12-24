import Foundation

/// Where a location is, for counting days abroad: decided on the phone from coarse built-in outlines, never by sending
/// coordinates anywhere.
enum PlaceRegion: String, Codable, Hashable {
    case unitedStates, abroad
    /// Too close to a border (or too imprecise a fix) to say. Never changes the "in the US / abroad" state.
    case uncertain
}

/// A coarse outline of the United States as INA 101(a)(38) (8 U.S.C. 1101(a)(38)) defines it "in a geographical sense":
/// the continental United States, Alaska, Hawaii, Puerto Rico, Guam, the US Virgin Islands and the Northern Mariana Islands.
/// American Samoa and the minor outlying islands (Midway, Wake…) are **not** in that list, so the app treats them as abroad.
///
/// The outlines were written for this app from well-known border points (the treaty lines along the 49th parallel, the
/// 45th parallel, 141°W, the 31°20′ and 31°47′ lines and the 1848/1853 Mexico boundary lines) and approximate river and lake
/// midlines. They are coarse on purpose (a few dozen points), so anywhere within `borderMarginKm` of a land or lake border
/// counts as `.uncertain`: twin cities such as Detroit/Windsor, Buffalo/Fort Erie, El Paso/Juárez or San Diego/Tijuana
/// don't open or close trips. Sea edges are drawn well offshore and never make a place uncertain. See DECISIONS.md.
enum USGeography {
    /// Within this distance of a land or lake border, a fix is `.uncertain` (the outline is only this good).
    static let borderMarginKm = 10.0
    /// Fixes within this distance of a border need a second fix in the same country before a trip opens or closes.
    static let nearBorderKm = 50.0
    /// Fixes less precise than this are ignored.
    static let maxAccuracyKm = 50.0

    struct Vertex {
        let lat: Double, lon: Double
        /// True when the edge from this vertex to the next is a land, river, lake or strait border with another country.
        let border: Bool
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
        var nearest = Double.infinity
        for poly in polygons {
            if contains(poly, lat: latitude, lon: longitude) { inside = true }
            nearest = Swift.min(nearest, borderDistanceKm(poly, lat: latitude, lon: longitude))
        }
        let near = nearest < nearBorderKm
        if nearest < borderMarginKm + accKm { return Classification(region: .uncertain, nearBorder: true) }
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

    /// Distance in km to the nearest border edge of `poly` (infinity if it has none).
    static func borderDistanceKm(_ poly: [Vertex], lat: Double, lon: Double) -> Double {
        var best = Double.infinity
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
            best = Swift.min(best, (px * px + py * py).squareRoot())
        }
        return best
    }

    // MARK: outlines

    private static func b(_ lat: Double, _ lon: Double) -> Vertex { Vertex(lat: lat, lon: lon, border: true) }
    private static func s(_ lat: Double, _ lon: Double) -> Vertex { Vertex(lat: lat, lon: lon, border: false) }
    private static func box(_ south: Double, _ west: Double, _ north: Double, _ east: Double) -> [Vertex] {
        [s(south, west), s(south, east), s(north, east), s(north, west)]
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
        // Pacific end of the Mexico border, out to sea
        b(32.5343, -117.1241), s(32.5, -117.5),
        // Pacific coast, offshore
        s(32.5, -119.5), s(34.0, -121.5), s(40.0, -125.5), s(46.0, -125.0), s(48.3, -125.0),
        // Strait of Juan de Fuca, Haro Strait, Boundary Pass
        b(48.49, -124.73), b(48.29, -124.0), b(48.25, -123.55), b(48.3, -123.25), b(48.45, -123.22), b(48.66, -123.25),
        b(48.78, -123.0), b(49.0, -123.32),
        // 49th parallel to Lake of the Woods (Northwest Angle)
        b(49.0, -95.15), b(49.38, -95.15), b(49.32, -94.95),
        // Rainy River, boundary lakes, Pigeon River
        b(48.84, -94.69), b(48.72, -94.0), b(48.6, -93.4), b(48.5, -92.7), b(48.25, -92.0), b(48.1, -91.45), b(48.25, -90.85),
        b(48.1, -90.05), b(48.0, -89.57),
        // Lake Superior (north of Isle Royale), St. Marys River
        b(48.12, -89.2), b(48.3, -88.6), b(47.8, -87.4), b(47.3, -85.8), b(46.75, -84.85), b(46.5, -84.35), b(46.3, -84.1),
        b(46.05, -83.9), b(45.98, -83.45),
        // Lake Huron, St. Clair River, Lake St. Clair, Detroit River
        b(45.6, -83.1), b(45.0, -82.5), b(44.0, -82.35), b(43.5, -82.2), b(42.97, -82.42), b(42.6, -82.52), b(42.35, -82.92),
        b(42.33, -83.03), b(42.30, -83.08), b(42.2, -83.13), b(42.03, -83.13),
        // Lake Erie (between Pelee Island and the Bass Islands), Niagara River
        b(41.95, -83.08), b(41.7, -82.68), b(41.68, -82.4), b(41.95, -82.0), b(42.15, -81.2), b(42.45, -80.1), b(42.65, -79.35),
        b(42.88, -78.93), b(43.08, -79.06), b(43.27, -79.07),
        // Lake Ontario, St. Lawrence River
        b(43.6, -78.7), b(43.63, -77.5), b(43.95, -76.55), b(44.15, -76.33), b(44.2, -76.15), b(44.35, -75.85), b(44.69, -75.49),
        b(45.0, -74.68),
        // 45th parallel, Quebec–New Hampshire–Maine border, St. John River, the 67°47′ line, St. Croix River
        b(45.01, -71.5), b(45.3, -71.08), b(45.85, -70.4), b(46.4, -70.05), b(47.46, -69.22), b(47.17, -68.89), b(47.36, -68.33),
        b(47.25, -67.95), b(47.06, -67.79), b(45.94, -67.78), b(45.6, -67.43), b(45.19, -67.28), b(45.07, -67.08), b(44.9, -67.0),
        b(44.81, -66.98), b(44.6, -67.05),
        // Atlantic coast, offshore (west of Grand Manan, the Bahamas and north of Cuba)
        s(44.2, -67.6), s(43.5, -68.6), s(42.0, -69.5), s(41.2, -69.7), s(40.8, -71.5), s(40.3, -73.5), s(38.5, -74.3),
        s(35.2, -75.2), s(33.5, -77.8), s(32.0, -80.2), s(30.5, -81.0), s(28.5, -80.2), s(27.0, -79.8), s(26.0, -79.85),
        s(25.3, -80.05), s(24.7, -80.5), s(24.4, -81.5), s(24.45, -82.0), s(24.5, -83.1),
        // Gulf of Mexico
        s(25.5, -87.0), s(26.0, -93.0), b(25.95, -96.5),
        // Rio Grande, mouth to El Paso
        b(25.956, -97.146), b(25.88, -97.5), b(26.06, -97.95), b(26.09, -98.27), b(26.38, -98.82), b(26.40, -99.02),
        b(26.56, -99.17), b(27.0, -99.45), b(27.50, -99.51), b(28.2, -100.3), b(28.70, -100.50), b(29.37, -100.90),
        b(29.8, -101.4), b(29.78, -102.1), b(29.6, -102.7), b(29.18, -102.95), b(28.98, -103.20), b(29.25, -103.75),
        b(29.56, -104.37), b(30.0, -104.7), b(30.63, -104.98), b(31.0, -105.4), b(31.3, -105.9), b(31.55, -106.2),
        b(31.74, -106.45), b(31.7837, -106.5284),
        // Land boundary lines to the Colorado River, then to the Pacific
        b(31.7837, -108.2084), b(31.3322, -108.2084), b(31.3322, -111.0749), b(32.4943, -114.8131), b(32.7186, -114.7195)
    ]

    /// Alaska east of 180°: the 141st meridian, the panhandle border, Dixon Entrance, offshore around the Gulf of Alaska and
    /// the Aleutians, and the 1867 line through the Bering Strait.
    static let alaska: [Vertex] = [
        b(69.65, -141.0), b(60.3, -141.0), b(59.8, -139.0), b(59.45, -136.4), b(59.62, -135.15), b(59.0, -133.9),
        b(58.5, -133.4), b(57.8, -132.9), b(56.8, -131.9), b(56.1, -130.1), b(55.92, -130.02), b(55.3, -130.1),
        b(54.72, -130.65), b(54.55, -132.7), s(54.4, -133.5),
        s(56.0, -136.0), s(58.0, -137.5), s(59.3, -141.0), s(59.5, -147.0), s(58.3, -151.0), s(56.0, -155.5), s(55.0, -159.0),
        s(53.5, -164.0), s(51.5, -170.0), s(51.2, -176.0), s(51.0, -180.0), b(60.0, -180.0), b(62.0, -175.0), b(63.8, -172.3),
        b(64.9, -169.9), b(65.7, -168.97), s(72.0, -168.97), s(72.0, -141.0)
    ]
}
