import XCTest
@testable import GreenCardCore

private func d(_ s: String) -> CivilDate { CivilDate(iso: s)! }

final class EdgeCaseTests: XCTestCase {
    func testClassifyRejectsInvalidAccuracyAndNonFiniteCoordinates() {
        let invalid = [
            USGeography.classify(latitude: 40.71, longitude: -74.01, accuracyMeters: -1),
            USGeography.classify(latitude: 40.71, longitude: -74.01, accuracyMeters: .nan),
            USGeography.classify(latitude: 40.71, longitude: -74.01, accuracyMeters: .infinity),
            USGeography.classify(latitude: .nan, longitude: -74.01),
            USGeography.classify(latitude: 40.71, longitude: .infinity),
            USGeography.classify(latitude: 95, longitude: -74.01),
            USGeography.classify(latitude: 40.71, longitude: -181)
        ]
        for c in invalid {
            XCTAssertEqual(c.region, .uncertain)
            XCTAssertTrue(c.nearBorder)
        }
    }

    func testISOParsingRejectsMalformedAndNonexistentDates() {
        for bad in ["2026-foo-01-02", "2026--01-02", "2026-02-30", "2026-13-01", "2025-02-29", "2026-00-10", "2026-01-00"] {
            XCTAssertNil(CivilDate(iso: bad), bad)
        }
        XCTAssertEqual(CivilDate(iso: "2024-02-29"), CivilDate(2024, 2, 29))
    }

    func testLocationQueueMixedNilAndTimestampedFixesOrderStrictly() {
        let t1 = Date(timeIntervalSince1970: 1_809_000_000)
        let t2 = t1.addingTimeInterval(3600)
        let chicago = CoarsePlace(latitude: 41.88, longitude: -87.63)
        var data = LocationData(mode: .background)
        var trips: [Trip] = []
        data.queue = [
            QueuedFix(day: d("2027-05-03"), region: .unitedStates, nearBorder: false, place: chicago, at: t2),
            QueuedFix(day: d("2027-05-01"), region: .unitedStates, nearBorder: false, place: chicago, at: nil),
            QueuedFix(day: d("2027-05-02"), region: .abroad, nearBorder: false, place: nil, at: t1)
        ]
        _ = LocationProcessor.process(&data, trips: &trips)
        XCTAssertEqual(data.travel.confirmed, .unitedStates)
        XCTAssertEqual(data.travel.lastFixAt, t2)
        XCTAssertEqual(trips.count, 1)
        XCTAssertEqual(trips[0].departed, d("2027-05-01"))
        XCTAssertEqual(trips[0].returned, d("2027-05-03"))
    }

    func testTripIsOngoingBoundaries() {
        let today = d("2027-05-10")
        XCTAssertTrue(Trip(departed: d("2027-05-09"), returned: nil).isOngoing(today: today))
        XCTAssertTrue(Trip(departed: today, returned: nil).isOngoing(today: today))
        XCTAssertFalse(Trip(departed: d("2027-05-11"), returned: nil).isOngoing(today: today))
        XCTAssertFalse(Trip(departed: d("2027-05-01"), returned: d("2027-05-09")).isOngoing(today: today))
    }

    func testAge14ReminderSkippedWhenTurned14BeforeResidentSince() {
        var p = Profile(residentSince: d("2027-06-01"), cardExpires: d("2037-06-01"))
        p.birthDate = d("2013-05-01") // turns 14 on 2027-05-01, before becoming a resident
        let plan = ReminderPlanner.plan(p, today: d("2027-01-01"))
        XCTAssertFalse(plan.contains { $0.kind == .age14 })
    }
}
