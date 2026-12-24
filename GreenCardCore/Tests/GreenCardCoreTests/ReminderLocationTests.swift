import XCTest
@testable import GreenCardCore

private func d(_ s: String) -> CivilDate { CivilDate(iso: s)! }

final class ReminderLocationTests: XCTestCase {
    func profile() -> Profile { Profile(cardType: .tenYear, residentSince: d("2020-01-15"), cardExpires: d("2030-01-15")) }
    func withTrips(_ t: [Trip]) -> Profile { var p = profile(); p.trips = t; return p }

    func testAddressReminderRepeatsUntilReported() {
        var p = profile()
        p.lastMove = d("2027-05-01")          // due 2027-05-11
        let plan = ReminderPlanner.plan(p, today: d("2027-05-01")).filter { $0.kind.rawValue.hasPrefix("addressChange") }
        XCTAssertEqual(plan.map(\.fireOn), [d("2027-05-02"), d("2027-05-06"), d("2027-05-08"), d("2027-05-12"), d("2027-05-19"),
                                            d("2027-05-26"), d("2027-06-09")])
        XCTAssertTrue(plan.allSatisfy { $0.about == d("2027-05-11") })
        p.lastMoveReported = true
        XCTAssertFalse(ReminderPlanner.plan(p, today: d("2027-05-01")).contains { $0.kind.rawValue.hasPrefix("addressChange") })
    }

    func testPastDueRemindersKeepComingAfterTheDeadline() {
        var p = profile()
        p.lastMove = d("2027-05-01")
        let later = ReminderPlanner.plan(p, today: d("2027-05-20")).filter { $0.kind == .addressChangePastDue }
        XCTAssertEqual(later.map(\.fireOn), [d("2027-05-26"), d("2027-06-09")])
    }

    func testNewPlaceQuestionReminders() {
        var w = PlaceWatch(home: CoarsePlace(latitude: 41.88, longitude: -87.63), homeSetOn: d("2027-01-01"))
        NewPlaceRule.record(CoarsePlace(latitude: 43.04, longitude: -87.91), region: .unitedStates, on: d("2027-05-01"), watch: &w)
        let plan = ReminderPlanner.plan(profile(), today: d("2027-05-01"), places: w).filter { $0.kind == .newPlaceQuestion }
        XCTAssertEqual(plan.map(\.fireOn), [d("2027-05-05"), d("2027-05-08"), d("2027-05-12")])
        NewPlaceRule.declineStay(&w)
        XCTAssertFalse(ReminderPlanner.plan(profile(), today: d("2027-05-01"), places: w).contains { $0.kind == .newPlaceQuestion })
        // Back home: no stay, no question.
        var w2 = PlaceWatch(home: CoarsePlace(latitude: 41.88, longitude: -87.63))
        NewPlaceRule.record(CoarsePlace(latitude: 41.88, longitude: -87.63), region: .unitedStates, on: d("2027-05-01"), watch: &w2)
        XCTAssertFalse(ReminderPlanner.plan(profile(), today: d("2027-05-01"), places: w2).contains { $0.kind == .newPlaceQuestion })
    }

    func testFiveMonthWarningComesBeforeTheSixMonthLine() {
        var p = profile()
        p.trips = [Trip(departed: d("2027-01-10"), returned: nil, detected: true)]
        let plan = ReminderPlanner.plan(p, today: d("2027-01-11"))
        // 150 days (about 5 months) and 170 days, both before the 180-day line (return by 2027-07-09).
        XCTAssertTrue(plan.contains(PlannedReminder(kind: .trip150, fireOn: d("2027-06-09"), about: d("2027-07-09"))))
        XCTAssertTrue(plan.contains(PlannedReminder(kind: .trip170, fireOn: d("2027-06-29"), about: d("2027-07-09"))))
        XCTAssertTrue(plan.contains(PlannedReminder(kind: .trip335, fireOn: d("2027-12-11"), about: d("2028-01-09"))))
    }

    /// Days in the US in the `years` years before filing on `x`, only from `residentSince` on (DECISIONS #7), counted
    /// directly day by day (independent of AbroadCounter and the calculator).
    private func presentDirect(_ trips: [Trip], fileOn x: CivilDate, years: Int, residentSince: CivilDate = CivilDate(1900, 1, 1)) -> Int {
        var n = 0, day = Swift.max(x.adding(years: -years), residentSince)
        while day < x {
            let abroad = trips.contains { t in
                let first = t.departed.adding(days: 1), last = (t.returned ?? CivilDate(9999, 1, 1)).adding(days: -1)
                return first <= day && day <= last
            }
            if !abroad { n += 1 }
            day = day.adding(days: 1)
        }
        return n
    }

    /// Checks `left` against a direct count: staying `left` more days after `today` and filing on the later of `base` and
    /// the day back still gives `need` days in the US; one more day doesn't.
    private func checkDaysLeft(_ left: Int, others: [Trip], trip: Trip, today: CivilDate, base: CivilDate, years: Int, need: Int,
                               residentSince: CivilDate, file: StaticString = #filePath, line: UInt = #line) {
        func count(back: CivilDate) -> Int {
            var t = trip; t.returned = back
            return presentDirect(others + [t], fileOn: Swift.max(base, back), years: years, residentSince: residentSince)
        }
        let back = today.adding(days: left + 1)       // abroad through today + left
        XCTAssertGreaterThanOrEqual(count(back: back), need, file: file, line: line)
        XCTAssertLessThan(count(back: back.adding(days: 1)), need, file: file, line: line)
    }

    // A past trip just under a year (no break in continuous residence), about 350 days abroad.
    let pastTrip = Trip(departed: d("2024-02-01"), returned: d("2025-01-20"))

    func testPresenceLowDayMatchesADirectCount() {
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        // Resident since 2020: the early filing date is past, so the person files on the day they come back.
        guard let low = PresenceWatch.lowDay(withTrips([pastTrip, now]), ongoing: now, path: .fiveYear, today: now.departed)
        else { return XCTFail("expected a day") }
        func trips(back x: CivilDate) -> [Trip] { var t = now; t.returned = x; return [pastTrip, t] }
        XCTAssertLessThan(presentDirect(trips(back: low), fileOn: low, years: 5), 913 + 30)
        let dayBefore = low.adding(days: -1)
        XCTAssertGreaterThanOrEqual(presentDirect(trips(back: dayBefore), fileOn: dayBefore, years: 5), 913 + 30)
        XCTAssertGreaterThan(low, now.departed)
    }

    func testPresenceReminderCountsOnlyFromResidentSince() {
        // Resident since 2026-01-15, one trip of about 11 months, leaving again 2027-02-01. Earliest filing 2030-10-17.
        let past = Trip(departed: d("2026-02-01"), returned: d("2027-01-10"))
        let now = Trip(departed: d("2027-02-01"), returned: nil)
        var p = Profile(cardType: .tenYear, residentSince: d("2026-01-15"), cardExpires: d("2036-01-15"))
        p.trips = [past, now]
        guard let low = PresenceWatch.lowDay(p, ongoing: now, path: .fiveYear, today: d("2027-02-02"))
        else { return XCTFail("expected a day") }
        func count(back x: CivilDate, from rs: CivilDate) -> Int {
            var t = now; t.returned = x
            return presentDirect([past, t], fileOn: Swift.max(d("2030-10-17"), x), years: 5, residentSince: rs)
        }
        XCTAssertLessThan(count(back: low, from: p.residentSince), 913 + 30)
        XCTAssertGreaterThanOrEqual(count(back: low.adding(days: -1), from: p.residentSince), 913 + 30)
        // Counting days before the green card as days in the US (the old mistake) would still show plenty on that day.
        XCTAssertGreaterThanOrEqual(count(back: low, from: CivilDate(1900, 1, 1)), 913 + 30)
        XCTAssertTrue(ReminderPlanner.plan(p, today: d("2027-02-02")).contains(PlannedReminder(kind: .presenceLow5, fireOn: low)))
    }

    func testPresenceReminderOnlyWhenItMatters() {
        var p = profile()
        p.trips = [Trip(departed: d("2027-01-05"), returned: nil)]
        // No earlier trips: a single trip would pass the 1-year line long before presence gets low.
        XCTAssertNil(PresenceWatch.lowDay(p, ongoing: p.trips[0], path: .fiveYear, today: d("2027-01-06")))
        XCTAssertFalse(ReminderPlanner.plan(p, today: d("2027-01-06")).contains { $0.kind == .presenceLow5 })
        // With a long earlier trip, it's planned; the 3-year one only for spouses of citizens.
        p.trips.append(Trip(departed: d("2023-03-01"), returned: d("2025-01-10")))
        let plan = ReminderPlanner.plan(p, today: d("2027-01-06"))
        XCTAssertTrue(plan.contains { $0.kind == .presenceLow5 })
        XCTAssertFalse(plan.contains { $0.kind == .presenceLow3 })
    }

    func testPresenceThreeYearPath() {
        let past = Trip(departed: d("2025-01-01"), returned: d("2025-12-01"))
        let now = Trip(departed: d("2026-06-01"), returned: nil)
        var married = withTrips([past, now]); married.marriedToCitizen = true; married.marriedSince = d("2019-01-01")
        guard let low = PresenceWatch.lowDay(married, ongoing: now, path: .threeYear, today: now.departed) else { return XCTFail("expected a day") }
        var t = now; t.returned = low
        XCTAssertLessThan(presentDirect([past, t], fileOn: low, years: 3), 548 + 30)
    }

    func testCapStillHolds() {
        var p = profile()
        p.lastMove = d("2027-05-01")
        p.trips = [Trip(departed: d("2027-04-20"), returned: nil), Trip(departed: d("2023-03-01"), returned: d("2025-01-10"))]
        var w = PlaceWatch(home: CoarsePlace(latitude: 41.88, longitude: -87.63))
        NewPlaceRule.record(CoarsePlace(latitude: 43.04, longitude: -87.91), region: .unitedStates, on: d("2027-05-01"), watch: &w)
        XCTAssertLessThanOrEqual(ReminderPlanner.plan(p, today: d("2027-05-01"), places: w).count, ReminderPlanner.maxPending)
    }

    // MARK: notice when leaving the US (DECISIONS #31)

    func testDepartureNoticeDates() {
        let t = Trip(departed: d("2027-01-05"), returned: nil)
        var p = profile(); p.trips = [t]
        let n = DepartureNotice(p, trip: t, today: d("2027-01-05"))
        XCTAssertEqual(n.fineUntil, d("2027-07-04"))           // 180 days: still under 6 months
        XCTAssertEqual(n.underAYearUntil, d("2028-01-04"))     // the day before the 1-year anniversary
        XCTAssertNil(n.daysLeftThreeYear)                      // not married to a citizen
    }

    func testDepartureNoticeDaysLeftMatchesADirectCount() {
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        let p = withTrips([pastTrip, now])
        let today = d("2027-01-15")
        guard let five = DepartureNotice(p, trip: now, today: today).fiveYear else { return XCTFail("expected a number") }
        checkDaysLeft(five.daysLeft, others: [pastTrip], trip: now, today: today, base: d("2024-10-17"), years: 5, need: 913,
                      residentSince: p.residentSince)
        XCTAssertNil(five.enoughFrom)
        XCTAssertEqual(five.fileOn, today.adding(days: five.daysLeft + 1))   // early filing date past: file on coming back
    }

    func testDepartureNoticeResidentLongAgoWithoutEarlierTrips() {
        // Resident since 2020, no trips: the early filing date (2024-10-17) is long past and the whole 5 years before
        // coming back are after the resident-since date, so about 913 days (half of 5 years) less the 10 so far is right.
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        var p = withTrips([now])
        let today = d("2027-01-15")
        let five = DepartureNotice(p, trip: now, today: today).daysLeftFiveYear
        XCTAssertEqual(five, 903)
        checkDaysLeft(five ?? 0, others: [], trip: now, today: today, base: d("2024-10-17"), years: 5, need: 913, residentSince: p.residentSince)
        // Married to a citizen but no marriage date: the 3-year path still counts from the green card.
        p.marriedToCitizen = true
        let three = DepartureNotice(p, trip: now, today: today).daysLeftThreeYear
        XCTAssertEqual(three, 538)
        checkDaysLeft(three ?? 0, others: [], trip: now, today: today, base: d("2022-10-17"), years: 3, need: 548, residentSince: p.residentSince)
    }

    func testDepartureNoticeResidentTwoYearsNoTrips() {
        // The reported bug: resident 2 years, no trips. It used to say about 903 days (counting 3 years before the green
        // card as days in the US). Only days from 2025-01-15 count, and the earliest filing date is 2029-10-17.
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        var p = Profile(cardType: .tenYear, residentSince: d("2025-01-15"), cardExpires: d("2035-01-15"))
        p.trips = [now]
        let today = d("2027-01-15")
        guard let five = DepartureNotice(p, trip: now, today: today).fiveYear else { return XCTFail("expected a number") }
        XCTAssertEqual(five.daysLeft, 813)   // was about 903
        XCTAssertEqual(five.fileOn, d("2029-10-17"))
        checkDaysLeft(five.daysLeft, others: [], trip: now, today: today, base: d("2029-10-17"), years: 5, need: 913,
                      residentSince: p.residentSince)
    }

    func testDepartureNoticeFourAndAHalfYearsWith300DaysAbroad() {
        let earlier = [Trip(departed: d("2023-03-01"), returned: d("2023-07-29")),   // 149 days abroad
                       Trip(departed: d("2024-05-01"), returned: d("2024-09-30")),   // 151
                       Trip(departed: d("2027-01-05"), returned: nil)]
        let others = Array(earlier.prefix(2)), now = earlier[2]
        XCTAssertEqual(others.map { $0.daysAbroad(today: d("2027-01-15")) }.reduce(0, +), 300)
        var p = Profile(cardType: .tenYear, residentSince: d("2022-07-15"), cardExpires: d("2032-07-15"))
        p.trips = earlier
        let today = d("2027-01-15")
        guard let five = DepartureNotice(p, trip: now, today: today).fiveYear else { return XCTFail("expected a number") }
        XCTAssertEqual(five.daysLeft, 753)
        checkDaysLeft(five.daysLeft, others: others, trip: now, today: today, base: d("2027-04-16"), years: 5, need: 913,
                      residentSince: p.residentSince)
    }

    func testDepartureNoticeMarriedThreeYearPath() {
        // Resident since 2025-10-01, married to a citizen since 2023: the 3 years before coming back reach before the green
        // card, and those days don't count. Earliest filing on the 3-year path: 2028-07-03.
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        var p = Profile(cardType: .tenYear, residentSince: d("2025-10-01"), cardExpires: d("2035-10-01"))
        p.trips = [now]; p.marriedToCitizen = true; p.marriedSince = d("2023-06-01")
        let today = d("2027-01-15")
        let n = DepartureNotice(p, trip: now, today: today)
        guard let three = n.threeYear else { return XCTFail("expected a number") }
        XCTAssertEqual(three.daysLeft, 448)
        XCTAssertEqual(three.fileOn, d("2028-07-03"))
        checkDaysLeft(three.daysLeft, others: [], trip: now, today: today, base: d("2028-07-03"), years: 3, need: 548,
                      residentSince: p.residentSince)
        XCTAssertNotNil(n.fiveYear)
        // Without a citizen spouse: no 3-year number.
        p.marriedToCitizen = false
        XCTAssertNil(DepartureNotice(p, trip: now, today: today).threeYear)
    }

    func testDepartureNoticeWhenShortEvenComingBackNow() {
        // Three trips of almost a year since becoming a resident: even back tomorrow, too few days by the early filing date
        // (2027-10-03). The notice gives the date there would be enough instead of a number.
        let others = [Trip(departed: d("2023-02-01"), returned: d("2024-01-20")),
                      Trip(departed: d("2024-02-01"), returned: d("2025-01-20")),
                      Trip(departed: d("2025-02-01"), returned: d("2026-01-20"))]
        let now = Trip(departed: d("2026-06-01"), returned: nil)
        var p = Profile(cardType: .tenYear, residentSince: d("2023-01-01"), cardExpires: d("2033-01-01"))
        p.trips = others + [now]
        let today = d("2026-06-02")
        guard let five = DepartureNotice(p, trip: now, today: today).fiveYear, let from = five.enoughFrom
        else { return XCTFail("expected a date") }
        XCTAssertEqual(five.daysLeft, 0)
        XCTAssertEqual(five.fileOn, d("2027-10-03"))
        var back = now; back.returned = today.adding(days: 1)
        XCTAssertGreaterThanOrEqual(presentDirect(others + [back], fileOn: from, years: 5, residentSince: p.residentSince), 913)
        XCTAssertLessThan(presentDirect(others + [back], fileOn: from.adding(days: -1), years: 5, residentSince: p.residentSince), 913)
        XCTAssertEqual(from, d("2028-06-26"))
    }

    func testWhichTripsGetTheDepartureNotice() {
        let today = d("2027-03-01")
        let done = Trip(departed: d("2026-05-01"), returned: d("2026-05-20"))
        let planned = Trip(departed: d("2027-06-01"), returned: nil)
        var ongoing = Trip(departed: d("2027-02-25"), returned: nil)
        // A trip that has started, with no return date, is new: notice.
        XCTAssertEqual(DepartureNotice.newDepartures(before: [done, planned], after: [done, planned, ongoing], today: today).map(\.id), [ongoing.id])
        // Editing it later (a note, the date): no second notice.
        var edited = ongoing; edited.note = "Visit"; edited.departed = d("2027-02-24")
        XCTAssertTrue(DepartureNotice.newDepartures(before: [ongoing], after: [edited], today: today).isEmpty)
        // A finished trip changed to "I'm still abroad": notice.
        ongoing.returned = d("2027-02-28")
        var reopened = ongoing; reopened.returned = nil
        XCTAssertEqual(DepartureNotice.newDepartures(before: [ongoing], after: [reopened], today: today).count, 1)
        // Typed in today as "left yesterday, back on the 20th": going on, so notice; and the days left count from today.
        let withReturn = Trip(departed: d("2027-02-28"), returned: d("2027-03-20"))
        XCTAssertEqual(DepartureNotice.newDepartures(before: [], after: [withReturn], today: today).count, 1)
        var p = profile(); p.trips = [withReturn]
        var open = withReturn; open.returned = nil
        XCTAssertEqual(DepartureNotice(p, trip: withReturn, today: today).daysLeftFiveYear,
                       DepartureNotice(p, trip: open, today: today).daysLeftFiveYear)
        // A planned trip with no return date, or a finished one: no notice.
        XCTAssertTrue(DepartureNotice.newDepartures(before: [], after: [planned, done], today: today).isEmpty)
        // A planned trip the app found has started (location moved its departure to today or earlier): notice.
        var started = planned; started.departed = today
        XCTAssertEqual(DepartureNotice.newDepartures(before: [planned], after: [started], today: today).count, 1)
    }
}
