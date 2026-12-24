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

    /// Twin cities across a border are too close for the coarse outline: they never move the count either way.
    func testBorderTownsAreUncertain() {
        let places: [(String, Double, Double)] = [
            ("Detroit", 42.33, -83.05), ("Windsor", 42.30, -83.02), ("Buffalo", 42.886, -78.878), ("Niagara Falls ON", 43.09, -79.08),
            ("El Paso", 31.76, -106.49), ("Ciudad Juárez", 31.69, -106.42), ("Tijuana center", 32.53, -117.03),
            ("Nogales AZ", 31.34, -110.94), ("Laredo", 27.5, -99.5), ("Calais ME", 45.19, -67.28), ("Blaine WA", 49.0, -122.75),
            ("Point Roberts", 48.98, -123.07), ("Sault Ste. Marie", 46.5, -84.35)
        ]
        for (name, lat, lon) in places { XCTAssertEqual(region(lat, lon), .uncertain, name) }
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
        XCTAssertEqual(region(48.75, -122.48, acc: 25_000), .uncertain)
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
