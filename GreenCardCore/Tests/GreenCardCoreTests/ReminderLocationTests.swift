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

    /// Cross-check with the calculator: coming back on the last day that still works, the Citizenship screen's date is
    /// `fileOn` (so the notice's date isn't moved by physical presence or by a trip of a year or more).
    private func checkCalculator(_ p: Profile, trip: Trip, outlook o: PresenceOutlook, path: NaturalizationPath, today: CivilDate,
                                 file: StaticString = #filePath, line: UInt = #line) {
        var q = p, t = trip
        t.returned = today.adding(days: o.daysLeft + 1)
        q.trips = p.trips.filter { $0.id != trip.id } + [t]
        // The calculator doesn't know the person can't file while abroad, so compare the later of its date and the day back.
        guard let r = NaturalizationCalculator.compute(q, path: path, today: today), let back = t.returned
        else { return XCTFail("no date", file: file, line: line) }
        XCTAssertEqual(Swift.max(r.earliestFiling, back), o.fileOn, file: file, line: line)
    }

    // Two past trips just under a year each (no break in continuous residence), 669 days abroad.
    let pastTrips = [Trip(departed: d("2023-02-01"), returned: d("2024-01-01")), Trip(departed: d("2024-03-01"), returned: d("2025-02-01"))]

    func testPresenceLowDayMatchesADirectCount() {
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        // Resident since 2020: the early filing date is past, so the person files on the day they come back.
        guard let low = PresenceWatch.lowDay(withTrips(pastTrips + [now]), ongoing: now, path: .fiveYear, today: now.departed)
        else { return XCTFail("expected a day") }
        func trips(back x: CivilDate) -> [Trip] { var t = now; t.returned = x; return pastTrips + [t] }
        XCTAssertLessThan(presentDirect(trips(back: low), fileOn: low, years: 5), 913 + 30)
        let dayBefore = low.adding(days: -1)
        XCTAssertGreaterThanOrEqual(presentDirect(trips(back: dayBefore), fileOn: dayBefore, years: 5), 913 + 30)
        XCTAssertGreaterThan(low, now.departed)
    }

    func testPresenceReminderCountsOnlyFromResidentSince() {
        // Resident since 2024-01-15, two trips of about 11 months, leaving again 2026-02-01. Earliest filing 2028-10-17.
        let past = [Trip(departed: d("2024-02-01"), returned: d("2025-01-01")), Trip(departed: d("2025-02-01"), returned: d("2026-01-01"))]
        let now = Trip(departed: d("2026-02-01"), returned: nil)
        var p = Profile(cardType: .tenYear, residentSince: d("2024-01-15"), cardExpires: d("2034-01-15"))
        p.trips = past + [now]
        guard let low = PresenceWatch.lowDay(p, ongoing: now, path: .fiveYear, today: d("2026-02-02"))
        else { return XCTFail("expected a day") }
        func count(back x: CivilDate, from rs: CivilDate) -> Int {
            var t = now; t.returned = x
            return presentDirect(past + [t], fileOn: Swift.max(d("2028-10-17"), x), years: 5, residentSince: rs)
        }
        XCTAssertLessThan(count(back: low, from: p.residentSince), 913 + 30)
        XCTAssertGreaterThanOrEqual(count(back: low.adding(days: -1), from: p.residentSince), 913 + 30)
        // Counting days before the green card as days in the US (the old mistake) would still show plenty on that day.
        XCTAssertGreaterThanOrEqual(count(back: low, from: CivilDate(1900, 1, 1)), 913 + 30)
        XCTAssertTrue(ReminderPlanner.plan(p, today: d("2026-02-02")).contains(PlannedReminder(kind: .presenceLow5, fireOn: low)))
    }

    func testPresenceReminderOnlyWhenItMatters() {
        var p = profile()
        p.trips = [Trip(departed: d("2027-01-05"), returned: nil)]
        // No earlier trips: a single trip passes the 1-year line long before presence gets low.
        XCTAssertNil(PresenceWatch.lowDay(p, ongoing: p.trips[0], path: .fiveYear, today: d("2027-01-06")))
        XCTAssertFalse(ReminderPlanner.plan(p, today: d("2027-01-06")).contains { $0.kind == .presenceLow5 })
        // With two long earlier trips, it's planned; the 3-year one only for spouses of citizens.
        p.trips += pastTrips
        let plan = ReminderPlanner.plan(p, today: d("2027-01-06"))
        XCTAssertTrue(plan.contains { $0.kind == .presenceLow5 })
        XCTAssertFalse(plan.contains { $0.kind == .presenceLow3 })
        // A trip of a year or more before it moves the filing date 4 years past that trip: presence isn't the limit.
        p.trips = [p.trips[0], Trip(departed: d("2023-03-01"), returned: d("2025-01-10"))]
        XCTAssertNil(PresenceWatch.lowDay(p, ongoing: p.trips[0], path: .fiveYear, today: d("2027-01-06")))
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
        let p = withTrips(pastTrips + [now])
        let today = d("2027-01-15")
        guard let five = DepartureNotice(p, trip: now, today: today).fiveYear else { return XCTFail("expected a number") }
        XCTAssertEqual(five.daysLeft, 234)
        checkDaysLeft(five.daysLeft, others: pastTrips, trip: now, today: today, base: d("2024-10-17"), years: 5, need: 913,
                      residentSince: p.residentSince)
        XCTAssertNil(five.enoughFrom)
        XCTAssertEqual(five.fileOn, today.adding(days: five.daysLeft + 1))   // early filing date past: file on coming back
        checkCalculator(p, trip: now, outlook: five, path: .fiveYear, today: today)
    }

    func testDepartureNoticeResidentLongAgoWithoutEarlierTrips() {
        // Resident since 2020, no trips: 913 days in the US in 5 years would allow about 900 days abroad, but a trip of a
        // year or more breaks continuous residence first, so days in the US aren't the limit (the old notice said 903).
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        var p = withTrips([now])
        let today = d("2027-01-15")
        var n = DepartureNotice(p, trip: now, today: today)
        XCTAssertNil(n.daysLeftFiveYear)
        XCTAssertTrue(n.oneYearLineComesFirst)
        p.marriedToCitizen = true
        n = DepartureNotice(p, trip: now, today: today)
        XCTAssertNil(n.daysLeftThreeYear)
        XCTAssertTrue(n.oneYearLineComesFirst)
    }

    func testDepartureNoticeResidentTwoYearsNoTrips() {
        // The reported case: resident 2 years, no trips. It used to say about 903 days, counting 3 years before the green
        // card as days in the US. Only days from 2025-01-15 count and the earliest filing date is 2029-10-17: about 813
        // days abroad would fit, which is past the 1-year line, so the notice gives that line instead of a number.
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        var p = Profile(cardType: .tenYear, residentSince: d("2025-01-15"), cardExpires: d("2035-01-15"))
        p.trips = [now]
        let n = DepartureNotice(p, trip: now, today: d("2027-01-15"))
        XCTAssertNil(n.fiveYear)
        XCTAssertTrue(n.oneYearLineComesFirst)
        // Back on the last day under a year, there are still enough days by the earliest filing date.
        var back = now; back.returned = Absence.returnByOneYear(departed: now.departed)
        XCTAssertGreaterThanOrEqual(presentDirect([back], fileOn: d("2029-10-17"), years: 5, residentSince: p.residentSince), 913)
    }

    func testDepartureNoticeFourAndAHalfYearsWith300DaysAbroad() {
        let others = [Trip(departed: d("2023-03-01"), returned: d("2023-07-29")),   // 149 days abroad
                      Trip(departed: d("2024-05-01"), returned: d("2024-09-30"))]   // 151
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        let today = d("2027-01-15")
        XCTAssertEqual(others.map { $0.daysAbroad(today: today) }.reduce(0, +), 300)
        var p = Profile(cardType: .tenYear, residentSince: d("2022-07-15"), cardExpires: d("2032-07-15"))
        p.trips = others + [now]
        // 300 days abroad: about 523 more would fit before the earliest date (2027-04-16), past the 1-year line.
        XCTAssertTrue(DepartureNotice(p, trip: now, today: today).oneYearLineComesFirst)
        // With another 302-day trip (602 in all), days in the US run short first.
        let more = Trip(departed: d("2025-02-01"), returned: d("2025-12-01"))
        p.trips = others + [more, now]
        guard let five = DepartureNotice(p, trip: now, today: today).fiveYear else { return XCTFail("expected a number") }
        XCTAssertEqual(five.daysLeft, 301)
        checkDaysLeft(five.daysLeft, others: others + [more], trip: now, today: today, base: d("2027-04-16"), years: 5, need: 913,
                      residentSince: p.residentSince)
        checkCalculator(p, trip: now, outlook: five, path: .fiveYear, today: today)
    }

    func testDepartureNoticeMarriedThreeYearPath() {
        // Resident since 2025-10-01, married to a citizen since 2023, one 303-day trip. The 3 years before the earliest
        // filing date on the 3-year path (2028-07-03) reach before the green card, and those days don't count.
        let past = Trip(departed: d("2026-01-01"), returned: d("2026-11-01"))
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        var p = Profile(cardType: .tenYear, residentSince: d("2025-10-01"), cardExpires: d("2035-10-01"))
        p.trips = [past, now]; p.marriedToCitizen = true; p.marriedSince = d("2023-06-01")
        let today = d("2027-01-15")
        let n = DepartureNotice(p, trip: now, today: today)
        guard let three = n.threeYear else { return XCTFail("expected a number") }
        XCTAssertEqual(three.daysLeft, 145)
        XCTAssertEqual(three.fileOn, d("2028-07-03"))
        checkDaysLeft(three.daysLeft, others: [past], trip: now, today: today, base: d("2028-07-03"), years: 3, need: 548,
                      residentSince: p.residentSince)
        checkCalculator(p, trip: now, outlook: three, path: .threeYear, today: today)
        // Counting the days before the green card (the old mistake) would allow more.
        var t = now; t.returned = today.adding(days: three.daysLeft + 2)
        XCTAssertGreaterThanOrEqual(presentDirect([past, t], fileOn: d("2028-07-03"), years: 3), 548)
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
