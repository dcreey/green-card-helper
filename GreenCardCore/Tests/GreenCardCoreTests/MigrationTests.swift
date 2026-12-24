import XCTest
@testable import GreenCardCore

/// Saved data from version 0.1.0 (1), the first TestFlight build, must still load after new fields are added.
/// Synthesized Codable fails on a missing key unless the field is Optional, and a failed load sends the user back to setup.
final class MigrationTests: XCTestCase {
    let v010 = """
    {"cardType":"tenYear","residentSince":{"year":2022,"month":3,"day":4},"cardExpires":{"year":2032,"month":3,"day":4},
     "selectiveServiceApplies":false,"selectiveServiceRegistered":false,"marriedToCitizen":false,"lastMoveReported":false,
     "trips":[{"id":"6F1C3E2A-0000-4000-8000-000000000001","departed":{"year":2024,"month":6,"day":1},
               "returned":{"year":2024,"month":6,"day":20},"note":"Made-up trip"},
              {"id":"6F1C3E2A-0000-4000-8000-000000000002","departed":{"year":2026,"month":12,"day":1},"note":""}]}
    """

    func testDecodesFirstTestFlightProfile() throws {
        let p = try JSONDecoder().decode(Profile.self, from: Data(v010.utf8))
        XCTAssertEqual(p.trips.count, 2)
        XCTAssertNil(p.trips[0].detected)
        XCTAssertNil(p.trips[1].returned)
        XCTAssertEqual(p.trips[0].daysAbroad(today: CivilDate(2026, 12, 24)), 18)
    }

    func testRoundTripKeepsDetectedFlag() throws {
        var p = try JSONDecoder().decode(Profile.self, from: Data(v010.utf8))
        p.trips[1].detected = true
        let again = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(again.trips[1].detected, true)
    }
}
