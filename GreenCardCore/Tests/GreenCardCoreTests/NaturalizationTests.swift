import XCTest
@testable import GreenCardCore

private func d(_ s: String) -> CivilDate { CivilDate(iso: s)! }

final class NaturalizationTests: XCTestCase {
    let today = d("2026-12-22")

    private func profile(since: String, trips: [Trip] = []) -> Profile {
        var p = Profile(residentSince: d(since), cardExpires: d(since).adding(years: 10))
        p.livingInStateSince = d(since)
        p.trips = trips
        return p
    }

    /// The worked example in USCIS Policy Manual Vol. 12, Part D, Ch. 6: a June 10, 2010 anniversary → file from March 12, 2010.
    func testUSCISPolicyManualExample() {
        let r = NaturalizationCalculator.compute(profile(since: "2005-06-10"), path: .fiveYear, today: today)!
        XCTAssertEqual(r.anniversary, d("2010-06-10"))
        XCTAssertEqual(r.earlyFilingDate, d("2010-03-12"))
        XCTAssertEqual(r.earliestFiling, d("2010-03-12"))
        XCTAssertEqual(r.limitingFactor, .earlyFilingWindow)
        XCTAssertTrue(r.warnings.isEmpty)
    }

    func testFiveYearNoTrips() {
        let r = NaturalizationCalculator.compute(profile(since: "2022-01-15"), path: .fiveYear, today: today)!
        XCTAssertEqual(r.anniversary, d("2027-01-15"))
        XCTAssertEqual(r.earliestFiling, d("2026-10-17")) // 90 days before
        XCTAssertEqual(r.presenceRequired, 913)
        // Presence is counted only from the resident-since date: 2022-01-15 through 2026-10-16.
        XCTAssertEqual(r.presenceAtEarliest, d("2022-01-15").days(to: d("2026-10-16")) + 1)
    }

    func testFeb29ResidentSince() {
        let r = NaturalizationCalculator.compute(profile(since: "2024-02-29"), path: .fiveYear, today: today)!
        XCTAssertEqual(r.anniversary, d("2029-03-01"))
        XCTAssertEqual(r.earliestFiling, d("2028-12-01"))
    }

    func testShortTripsDoNotChangeDateButSixMonthTripWarns() {
        let trips = [Trip(departed: d("2023-03-01"), returned: d("2023-03-20")),
                     Trip(departed: d("2024-05-01"), returned: d("2024-05-01").adding(days: 200))] // 199 days abroad
        let r = NaturalizationCalculator.compute(profile(since: "2022-01-15", trips: trips), path: .fiveYear, today: today)!
        XCTAssertEqual(r.earliestFiling, d("2026-10-17"))
        XCTAssertEqual(r.warnings, [.presumedBreak(daysAbroad: 199, departed: d("2024-05-01"))])
    }

    func testOneYearAbsenceMovesDateToReturnPlusFourYearsOneDay() {
        let ret = d("2024-03-01")
        let trips = [Trip(departed: d("2023-01-01"), returned: ret)] // 424 days abroad
        let r = NaturalizationCalculator.compute(profile(since: "2021-01-01", trips: trips), path: .fiveYear, today: today)!
        XCTAssertEqual(r.earliestFiling, d("2028-03-02"))
        XCTAssertEqual(r.limitingFactor, .longAbsence)
        XCTAssertEqual(r.dateWithoutPresumption, d("2028-09-01"))
        XCTAssertTrue(r.warnings.contains(.brokenResidence(daysAbroad: 424, departed: d("2023-01-01"))))
    }

    func testOneYearAbsenceThreeYearPath() {
        var p = profile(since: "2021-01-01", trips: [Trip(departed: d("2022-01-01"), returned: d("2023-02-01"))])
        p.marriedToCitizen = true
        p.marriedSince = d("2019-01-01")
        let r = NaturalizationCalculator.compute(p, path: .threeYear, today: today)!
        XCTAssertEqual(r.earliestFiling, d("2025-02-02"))  // return + 2 years + 1 day
        XCTAssertEqual(r.dateWithoutPresumption, d("2025-08-01"))
    }

    func testReturnDayBeforeAnniversaryIsNotABreakButAnniversaryIs() {
        let dep = d("2023-01-01")
        let before = NaturalizationCalculator.compute(profile(since: "2021-01-01", trips: [Trip(departed: dep, returned: d("2023-12-31"))]),
                                                      path: .fiveYear, today: today)!
        XCTAssertNotEqual(before.limitingFactor, .longAbsence)
        XCTAssertEqual(before.warnings, [.presumedBreak(daysAbroad: 363, departed: dep)])
        let on = NaturalizationCalculator.compute(profile(since: "2021-01-01", trips: [Trip(departed: dep, returned: d("2024-01-01"))]),
                                                  path: .fiveYear, today: today)!
        XCTAssertEqual(on.limitingFactor, .longAbsence)
        XCTAssertEqual(on.earliestFiling, d("2028-01-02"))
        XCTAssertEqual(on.warnings, [.brokenResidence(daysAbroad: 364, departed: dep)])
    }

    func testPhysicalPresenceShortfallPushesDateLater() {
        // Resident since 2021-01-01; abroad most of 2022–2024 in trips under 6 months each, with short visits home.
        var trips: [Trip] = []
        var dep = d("2021-02-01")
        for _ in 0..<12 { // 12 trips of 170 days abroad, 10 days home between them
            trips.append(Trip(departed: dep, returned: dep.adding(days: 171)))
            dep = dep.adding(days: 181)
        }
        let p = profile(since: "2021-01-01", trips: trips)
        let r = NaturalizationCalculator.compute(p, path: .fiveYear, today: today)!
        XCTAssertEqual(r.limitingFactor, .physicalPresence)
        XCTAssertGreaterThan(r.earliestFiling, d("2025-10-03"))
        XCTAssertEqual(r.presenceAtEarliest, 913)
        // One day earlier would not have been enough.
        let start = r.earliestFiling.adding(days: -1).adding(years: -5)
        let end = r.earliestFiling.adding(days: -2)
        let counter = AbroadCounter(trips: trips, today: today)
        let presentDayBefore = start.days(to: end) + 1 - counter.daysAbroad(from: start, to: end)
        XCTAssertLessThan(presentDayBefore, 913)
        XCTAssertTrue(r.warnings.isEmpty, "trips under 181 days don't warn")
    }

    func testThreeYearPathMarriageMustBeCompleteOnFilingDay() {
        var p = profile(since: "2023-01-10")
        p.marriedToCitizen = true
        p.marriedSince = d("2024-05-01")
        let r = NaturalizationCalculator.compute(p, path: .threeYear, today: today)!
        XCTAssertEqual(r.earlyFilingDate, d("2025-10-12")) // 2026-01-10 − 90 days
        XCTAssertEqual(r.earliestFiling, d("2027-05-01"))  // the 90-day window doesn't shorten the marriage
        XCTAssertEqual(r.limitingFactor, .marriage)
    }

    func testThreeYearPathEarlyFilingWhenMarriedLongEnough() {
        var p = profile(since: "2023-01-10")
        p.marriedToCitizen = true
        p.marriedSince = d("2020-06-01")
        let r = NaturalizationCalculator.compute(p, path: .threeYear, today: today)!
        XCTAssertEqual(r.earliestFiling, d("2025-10-12"))
        XCTAssertEqual(r.limitingFactor, .earlyFilingWindow)
        XCTAssertEqual(r.presenceRequired, 548)
    }

    func testThreeYearPathSpouseCitizenship() {
        var p = profile(since: "2023-01-10")
        p.marriedToCitizen = true
        p.marriedSince = d("2020-06-01")
        p.spouseCitizenSince = d("2024-02-01")
        let r = NaturalizationCalculator.compute(p, path: .threeYear, today: today)!
        XCTAssertEqual(r.earliestFiling, d("2027-02-01"))
        XCTAssertEqual(r.limitingFactor, .spouseCitizenship)
    }

    func testThreeYearPathNeedsMarriage() {
        XCTAssertNil(NaturalizationCalculator.compute(profile(since: "2023-01-10"), path: .threeYear, today: today))
        var p = profile(since: "2023-01-10")
        p.marriedToCitizen = true
        XCTAssertNil(NaturalizationCalculator.compute(p, path: .threeYear, today: today), "no marriage date")
    }

    func testAllSortsEarliestFirst() {
        var p = profile(since: "2023-01-10")
        p.marriedToCitizen = true
        p.marriedSince = d("2020-06-01")
        let all = NaturalizationCalculator.all(p, today: today)
        XCTAssertEqual(all.map(\.path), [.threeYear, .fiveYear])
    }

    func testCurrentlyAbroadWarns() {
        let p = profile(since: "2023-01-10", trips: [Trip(departed: d("2026-12-01"), returned: nil)])
        let r = NaturalizationCalculator.compute(p, path: .fiveYear, today: today)!
        XCTAssertTrue(r.warnings.contains(.currentlyAbroad))
    }

    func testOngoingTripOverAYearUsesTomorrowAsReturn() {
        let p = profile(since: "2021-01-10", trips: [Trip(departed: d("2025-06-01"), returned: nil)]) // 569 days so far
        let r = NaturalizationCalculator.compute(p, path: .fiveYear, today: today)!
        XCTAssertEqual(r.earliestFiling, d("2030-12-24")) // tomorrow (2026-12-23) + 4 years + 1 day
        XCTAssertTrue(r.warnings.contains(.currentlyAbroad))
    }

    func testPlannedTripCountsInWhatIf() {
        let base = NaturalizationCalculator.compute(profile(since: "2023-01-10"), path: .fiveYear, today: today)!
        let planned = Trip(departed: d("2027-01-01"), returned: d("2028-03-01"))
        let r = NaturalizationCalculator.compute(profile(since: "2023-01-10", trips: [planned]), path: .fiveYear, today: today)!
        XCTAssertGreaterThan(r.earliestFiling, base.earliestFiling)
        XCTAssertEqual(r.earliestFiling, d("2032-03-02"))
    }

    func testTripsBeforeResidenceIgnored() {
        let p = profile(since: "2022-01-15", trips: [Trip(departed: d("2019-01-01"), returned: d("2021-01-01"))])
        let r = NaturalizationCalculator.compute(p, path: .fiveYear, today: today)!
        XCTAssertEqual(r.earliestFiling, d("2026-10-17"))
        XCTAssertTrue(r.warnings.isEmpty)
    }

    func testStateResidenceWarning() {
        var p = profile(since: "2022-01-15")
        p.livingInStateSince = d("2026-09-01")
        let r = NaturalizationCalculator.compute(p, path: .fiveYear, today: today)!
        XCTAssertEqual(r.warnings, [.stateResidence(metOn: d("2026-12-01"))])
        p.livingInStateSince = nil
        XCTAssertEqual(NaturalizationCalculator.compute(p, path: .fiveYear, today: today)!.warnings, [.noStateDate])
    }

    func testConditionalResidentClockStartsAtResidentSince() {
        var p = profile(since: "2022-03-01")
        p.cardType = .conditionalMarriage
        p.cardExpires = d("2024-03-01")
        p.removalPetitionFiled = d("2024-01-15")
        XCTAssertEqual(NaturalizationCalculator.compute(p, path: .fiveYear, today: today)!.earliestFiling, d("2026-12-01"))
    }
}
