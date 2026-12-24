import XCTest
@testable import GreenCardCore

final class GeographyTests: XCTestCase {
    private func region(_ lat: Double, _ lon: Double, acc: Double = 0) -> PlaceRegion {
        USGeography.classify(latitude: lat, longitude: lon, accuracyMeters: acc).region
    }

    func testInsideTheUS() {
        let places: [(String, Double, Double)] = [
            ("New York", 40.71, -74.01), ("Los Angeles", 34.05, -118.24), ("Chicago", 41.88, -87.63), ("Miami Beach", 25.79, -80.13),
            ("Seattle", 47.61, -122.33), ("Bellingham", 48.75, -122.48), ("San Diego", 32.72, -117.16), ("Tucson", 32.22, -110.97),
            ("Houston", 29.76, -95.37), ("Key West", 24.555, -81.78), ("Dry Tortugas", 24.63, -82.87), ("Bar Harbor", 44.39, -68.2),
            ("Nantucket", 41.28, -70.1), ("Montauk", 41.07, -71.86), ("Cleveland", 41.5, -81.69), ("Duluth", 46.79, -92.1),
            ("Isle Royale", 48.0, -88.9), ("Burlington VT", 44.48, -73.21), ("Bangor", 44.8, -68.77), ("Ann Arbor", 42.28, -83.74),
            ("Washington DC", 38.9, -77.04), ("Denver", 39.74, -104.99),
            ("Anchorage", 61.22, -149.9), ("Juneau", 58.3, -134.42), ("Ketchikan", 55.34, -131.64), ("Fairbanks", 64.84, -147.72),
            ("Utqiagvik", 71.29, -156.79), ("Nome", 64.5, -165.41), ("Unalaska", 53.87, -166.54), ("Attu", 52.9, 173.2),
            ("Honolulu", 21.31, -157.86), ("Hilo", 19.72, -155.08), ("San Juan", 18.47, -66.11), ("Ponce", 18.01, -66.61),
            ("Charlotte Amalie", 18.34, -64.93), ("Christiansted", 17.75, -64.7), ("Hagåtña, Guam", 13.48, 144.75),
            ("Saipan", 15.18, 145.75)
        ]
        for (name, lat, lon) in places { XCTAssertEqual(region(lat, lon), .unitedStates, name) }
    }

    func testAbroad() {
        let places: [(String, Double, Double)] = [
            ("Toronto", 43.65, -79.38), ("Vancouver", 49.28, -123.12), ("Montreal", 45.5, -73.57), ("Kingston ON", 44.23, -76.48),
            ("Thunder Bay", 48.38, -89.25), ("Winnipeg", 49.9, -97.14), ("Calgary", 51.05, -114.07), ("Whitehorse", 60.72, -135.06),
            ("Prince Rupert", 54.31, -130.32), ("Halifax", 44.65, -63.57), ("Mexico City", 19.43, -99.13), ("Monterrey", 25.67, -100.31),
            ("Ensenada", 31.87, -116.6), ("Hermosillo", 29.07, -110.96), ("Cancún", 21.16, -86.85), ("Havana", 23.13, -82.38),
            ("Nassau", 25.05, -77.35), ("Bimini", 25.73, -79.28), ("Freeport, Bahamas", 26.53, -78.7), ("Santo Domingo", 18.49, -69.93),
            ("Road Town, Tortola", 18.43, -64.62), ("Pago Pago, American Samoa", -14.28, -170.7), ("Midway", 28.21, -177.38),
            ("London", 51.51, -0.13), ("Tokyo", 35.68, 139.69), ("Manila", 14.6, 120.98), ("Provideniya", 64.42, -173.23),
            ("Petropavlovsk", 53.02, 158.65), ("Lagos", 6.52, 3.38), ("São Paulo", -23.55, -46.63)
        ]
        for (name, lat, lon) in places { XCTAssertEqual(region(lat, lon), .abroad, name) }
    }

    /// Twin cities across a border, a few km from the line (Natural Earth 1:10m borders, DECISIONS #30).
    func testTwinCitiesAreOnTheRightSide() {
        let us: [(String, Double, Double)] = [
            ("Detroit (Midtown)", 42.3594, -83.0647), ("San Diego", 32.7157, -117.1611), ("San Ysidro", 32.5556, -117.047),
            ("El Paso (Five Points)", 31.78, -106.46), ("Buffalo", 42.8864, -78.8784), ("Point Roberts, WA", 48.98, -123.06),
            ("Calexico", 32.6789, -115.4989), ("Laredo", 27.5306, -99.4803), ("Sault Ste. Marie MI", 46.495, -84.345),
            ("Champlain NY", 44.987, -73.446), ("Imperial Beach", 32.5839, -117.1131)
        ]
        let abroad: [(String, Double, Double)] = [
            ("Windsor (south)", 42.27, -83.0), ("Tijuana (Zona Río)", 32.525, -117.02), ("Ciudad Juárez (centro)", 31.7389, -106.487),
            ("Niagara Falls ON", 43.0896, -79.0849), ("Mexicali", 32.6245, -115.4523), ("Nuevo Laredo", 27.48, -99.516),
            ("Matamoros", 25.869, -97.5027), ("Nogales, Sonora", 31.308, -110.942), ("Tsawwassen BC", 49.017, -123.085),
            ("Campobello NB", 44.88, -66.93), ("Beaver Creek YT", 62.383, -140.875)
        ]
        for (name, lat, lon) in us { XCTAssertEqual(region(lat, lon), .unitedStates, name) }
        for (name, lat, lon) in abroad { XCTAssertEqual(region(lat, lon), .abroad, name) }
    }

    /// Right at the line (within the 1.5 km margin, or 5 km of a typed-in sea boundary) the app doesn't guess.
    func testRightAtTheBorderIsUncertain() {
        let places: [(String, Double, Double)] = [
            ("Detroit (downtown riverfront)", 42.3314, -83.0458), ("El Paso (downtown)", 31.7587, -106.4869),
            ("Tijuana (centro)", 32.5333, -117.0333), ("Blaine WA", 49.0, -122.75), ("Calais ME", 45.19, -67.28),
            ("Derby Line VT", 45.004, -72.099), ("Lubec ME", 44.86, -66.98), ("Brownsville", 25.9017, -97.4975),
            ("Hyder AK", 55.917, -130.025), ("Playas de Tijuana", 32.52, -117.12)
        ]
        for (name, lat, lon) in places { XCTAssertEqual(region(lat, lon), .uncertain, name) }
    }

    /// Natural Earth drew the straight lines up to about 1 km off; they're snapped back. Half a km either side must never be
    /// the wrong country, and 2 km either side must be the right one.
    func testTreatyLinesAreExact() {
        let km = 1 / 111.2
        for lon in [-122.5, -117.0, -110.0, -104.0, -97.5] {          // 49th parallel
            XCTAssertNotEqual(region(49 - 0.5 * km, lon), .abroad, "49th, \(lon), US side")
            XCTAssertNotEqual(region(49 + 0.5 * km, lon), .unitedStates, "49th, \(lon), Canada side")
            XCTAssertEqual(region(49 - 2 * km, lon), .unitedStates, "49th, \(lon)")
            XCTAssertEqual(region(49 + 2 * km, lon), .abroad, "49th, \(lon)")
        }
        for lon in [-108.5, -109.5, -110.5] {                         // 31°20′
            XCTAssertNotEqual(region(31.3322 + 0.5 * km, lon), .abroad, "31°20′, \(lon)")
            XCTAssertNotEqual(region(31.3322 - 0.5 * km, lon), .unitedStates, "31°20′, \(lon)")
            XCTAssertEqual(region(31.3322 + 2 * km, lon), .unitedStates, "31°20′, \(lon)")
            XCTAssertEqual(region(31.3322 - 2 * km, lon), .abroad, "31°20′, \(lon)")
        }
        for lon in [-107.0, -107.8] {                                  // 31°47′
            XCTAssertNotEqual(region(31.7837 + 0.5 * km, lon), .abroad, "31°47′, \(lon)")
            XCTAssertNotEqual(region(31.7837 - 0.5 * km, lon), .unitedStates, "31°47′, \(lon)")
            XCTAssertEqual(region(31.7837 + 2 * km, lon), .unitedStates, "31°47′, \(lon)")
            XCTAssertEqual(region(31.7837 - 2 * km, lon), .abroad, "31°47′, \(lon)")
        }
        for lat in [61.0, 65.0, 69.0] {                                // 141st meridian
            let kmLon = km / cos(lat * .pi / 180)
            XCTAssertEqual(region(lat, -141 - 2 * kmLon), .unitedStates, "141°W, \(lat)")
            XCTAssertEqual(region(lat, -141 + 2 * kmLon), .abroad, "141°W, \(lat)")
        }
    }

    func testBorderAreaNeverCountsAsTheWrongCountry() {
        // Close to the line: either the right country or "uncertain", never the other one.
        XCTAssertNotEqual(region(32.47, -116.95), .unitedStates, "Tijuana (east)")
        XCTAssertNotEqual(region(32.62, -115.45), .unitedStates, "Mexicali")
        XCTAssertNotEqual(region(48.43, -123.37), .unitedStates, "Victoria BC")
        XCTAssertNotEqual(region(49.1, -122.8), .unitedStates, "Surrey BC")
        XCTAssertNotEqual(region(32.68, -115.5), .abroad, "Calexico")
        XCTAssertNotEqual(region(32.64, -117.08), .abroad, "Chula Vista")
        XCTAssertNotEqual(region(48.53, -123.02), .abroad, "Friday Harbor")
    }

    func testImpreciseFixesAreUncertain() {
        XCTAssertEqual(region(40.71, -74.01, acc: 80_000), .uncertain)
        // Reduced accuracy widens the border margin: Bellingham is about 28 km from the line.
        XCTAssertEqual(region(48.75, -122.48, acc: 3_000), .unitedStates)
        XCTAssertEqual(region(48.75, -122.48, acc: 27_000), .uncertain)
        // San Ysidro is about 1.7 km from the line: fine with a precise fix, uncertain with a 500 m one.
        XCTAssertEqual(region(32.5556, -117.047, acc: 50), .unitedStates)
        XCTAssertEqual(region(32.5556, -117.047, acc: 500), .uncertain)
    }

    func testNearBorderFlag() {
        XCTAssertTrue(USGeography.classify(latitude: 48.75, longitude: -122.48).nearBorder)    // Bellingham
        XCTAssertFalse(USGeography.classify(latitude: 40.71, longitude: -74.01).nearBorder)    // New York
        XCTAssertFalse(USGeography.classify(latitude: 21.31, longitude: -157.86).nearBorder)   // Honolulu
    }
}

final class LocationRuleTextTests: XCTestCase {
    func testRulesLinkedFromTheTripsScreenExist() {
        let book = RuleBook.load()
        for id in ["travel-180-days", "continuous-residence", "travel-one-year", "physical-presence", "where-the-us-is", "address-change"] {
            XCTAssertNotNil(book.rule(id), id)
        }
        XCTAssertTrue(book.rule("where-the-us-is")!.en.body.contains("American Samoa"))
    }
}
