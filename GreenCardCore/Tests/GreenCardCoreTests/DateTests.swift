import XCTest
@testable import GreenCardCore

private func d(_ s: String) -> CivilDate { CivilDate(iso: s)! }

final class CivilDateTests: XCTestCase {
    func testAddingDaysAcrossMonthYearAndLeapDay() {
        XCTAssertEqual(d("2024-02-28").adding(days: 1), d("2024-02-29"))
        XCTAssertEqual(d("2023-02-28").adding(days: 1), d("2023-03-01"))
        XCTAssertEqual(d("2025-12-31").adding(days: 1), d("2026-01-01"))
        XCTAssertEqual(d("2026-03-01").adding(days: -1), d("2026-02-28"))
    }

    func testDaysBetween() {
        XCTAssertEqual(d("2026-01-01").days(to: d("2026-01-01")), 0)
        XCTAssertEqual(d("2026-01-01").days(to: d("2027-01-01")), 365)
        XCTAssertEqual(d("2024-01-01").days(to: d("2025-01-01")), 366)
        XCTAssertEqual(d("2026-01-10").days(to: d("2026-01-01")), -9)
    }

    func testDaylightSavingDoesNotShiftDays() {
        // US DST starts 2026-03-08; arithmetic is in UTC so this is exactly 1 day.
        XCTAssertEqual(d("2026-03-07").days(to: d("2026-03-08")), 1)
        XCTAssertEqual(d("2026-03-07").adding(days: 1), d("2026-03-08"))
        XCTAssertEqual(d("2026-11-01").adding(days: 1), d("2026-11-02"))
    }

    func testFromDateUsesGivenTimeZone() {
        // 2026-06-01 03:00 UTC is still May 31 in Los Angeles.
        let instant = Date(timeIntervalSince1970: 1_780_282_800)
        XCTAssertEqual(CivilDate(instant, in: TimeZone(identifier: "UTC")!), d("2026-06-01"))
        XCTAssertEqual(CivilDate(instant, in: TimeZone(identifier: "America/Los_Angeles")!), d("2026-05-31"))
    }

    func testLocalDateRoundTrips() {
        for s in ["2026-03-08", "2026-11-01", "2024-02-29", "2026-12-31"] {
            XCTAssertEqual(CivilDate(d(s).localDate), d(s))
        }
    }

    func testAddingYearsFeb29BecomesMarch1() {
        XCTAssertEqual(d("2024-02-29").adding(years: 5), d("2029-03-01"))
        XCTAssertEqual(d("2024-02-29").adding(years: 4), d("2028-02-29"))
        XCTAssertEqual(d("2024-02-29").adding(years: -1), d("2023-03-01"))
        XCTAssertEqual(d("2021-06-10").adding(years: 5), d("2026-06-10"))
    }

    func testAddingMonthsClampsToMonthEnd() {
        XCTAssertEqual(d("2026-08-31").adding(months: -6), d("2026-02-28"))
        XCTAssertEqual(d("2026-01-31").adding(months: 1), d("2026-02-28"))
        XCTAssertEqual(d("2024-01-31").adding(months: 1), d("2024-02-29"))
        XCTAssertEqual(d("2026-05-15").adding(months: 36), d("2029-05-15"))
    }

    func testISOParsing() {
        XCTAssertEqual(CivilDate(iso: "2026-12-22"), CivilDate(2026, 12, 22))
        XCTAssertNil(CivilDate(iso: "2026-12"))
        XCTAssertNil(CivilDate(iso: "hello"))
        XCTAssertEqual(d("2026-12-22").description, "2026-12-22")
    }
}

final class TripTests: XCTestCase {
    let today = d("2026-12-22")

    func testDepartureAndReturnDaysCountAsPresent() {
        XCTAssertEqual(Trip(departed: d("2026-01-01"), returned: d("2026-01-01")).daysAbroad(today: today), 0, "same-day return")
        XCTAssertEqual(Trip(departed: d("2026-01-01"), returned: d("2026-01-02")).daysAbroad(today: today), 0, "next-day return")
        XCTAssertEqual(Trip(departed: d("2026-01-01"), returned: d("2026-01-03")).daysAbroad(today: today), 1)
        XCTAssertEqual(Trip(departed: d("2026-01-01"), returned: d("2026-01-11")).daysAbroad(today: today), 9)
    }

    func testOngoingTripCountsThroughToday() {
        XCTAssertEqual(Trip(departed: d("2026-12-20"), returned: nil).daysAbroad(today: today), 2)
        XCTAssertEqual(Trip(departed: d("2026-12-22"), returned: nil).daysAbroad(today: today), 0)
    }

    func testAbroadRange() {
        XCTAssertNil(Trip(departed: d("2026-01-01"), returned: d("2026-01-02")).abroadRange(today: today))
        XCTAssertEqual(Trip(departed: d("2026-01-01"), returned: d("2026-01-05")).abroadRange(today: today), d("2026-01-02")...d("2026-01-04"))
    }

    func testAbsenceThresholds180AndOneYear() {
        XCTAssertEqual(Absence.level(daysAbroad: 180), .none)
        XCTAssertEqual(Absence.level(daysAbroad: 181), .overSixMonths)
        XCTAssertEqual(Absence.level(daysAbroad: 364), .overSixMonths)
        XCTAssertEqual(Absence.level(daysAbroad: 365), .oneYearOrMore)
        // Leaving Jan 1 and returning by the 180-day "return by" date leaves exactly 180 days abroad.
        let dep = d("2026-01-01")
        XCTAssertEqual(Trip(departed: dep, returned: Absence.returnBy180(departed: dep)).daysAbroad(today: today), 180)
        XCTAssertEqual(Trip(departed: dep, returned: Absence.returnBy180(departed: dep).adding(days: 1)).daysAbroad(today: today), 181)
        XCTAssertEqual(Trip(departed: dep, returned: Absence.returnByOneYear(departed: dep)).daysAbroad(today: today), 364)
        XCTAssertEqual(Absence.returnByOneYear(departed: dep), d("2027-01-01"))
        // In a leap year the one-year return date is a day before the anniversary (conservative).
        XCTAssertEqual(Absence.returnByOneYear(departed: d("2024-01-01")), d("2024-12-31"))
    }

    func testCounterMergesOverlapsAndClipsWindows() {
        let trips = [Trip(departed: d("2026-01-01"), returned: d("2026-01-11")),   // abroad Jan 2–10
                     Trip(departed: d("2026-01-05"), returned: d("2026-01-15"))]  // abroad Jan 6–14 (overlaps)
        let c = AbroadCounter(trips: trips, today: today)
        XCTAssertEqual(c.daysAbroad(from: d("2025-01-01"), to: d("2026-12-31")), 13) // Jan 2–14
        XCTAssertEqual(c.daysAbroad(from: d("2026-01-10"), to: d("2026-01-12")), 3)
        XCTAssertEqual(c.daysAbroad(from: d("2026-02-01"), to: d("2026-01-01")), 0, "reversed window")
    }

    func testCounterTripAcrossWindowStart() {
        let c = AbroadCounter(trips: [Trip(departed: d("2020-12-01"), returned: d("2021-01-31"))], today: today) // abroad Dec 2 – Jan 30
        XCTAssertEqual(c.daysAbroad(from: d("2021-01-01"), to: d("2026-01-01")), 30)
    }
}
