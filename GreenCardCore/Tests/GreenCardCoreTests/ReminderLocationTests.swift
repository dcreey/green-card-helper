import XCTest
@testable import GreenCardCore

private func d(_ s: String) -> CivilDate { CivilDate(iso: s)! }

final class ReminderLocationTests: XCTestCase {
    func profile() -> Profile { Profile(cardType: .tenYear, residentSince: d("2020-01-15"), cardExpires: d("2030-01-15")) }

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

    /// Days in the US in the 5 years before `x`, counted directly day by day (independent of AbroadCounter).
    private func presentDirect(_ trips: [Trip], before x: CivilDate, years: Int) -> Int {
        var n = 0, day = x.adding(years: -years)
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

    func testPresenceLowDayMatchesADirectCount() {
        let past = Trip(departed: d("2023-03-01"), returned: d("2025-01-10"))      // about 680 days abroad
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        guard let low = PresenceWatch.lowDay(trips: [past, now], ongoing: now, path: .fiveYear) else { return XCTFail("expected a day") }
        func trips(endingBefore x: CivilDate) -> [Trip] { var t = now; t.returned = x; return [past, t] }
        XCTAssertLessThan(presentDirect(trips(endingBefore: low), before: low, years: 5), 913 + 30)
        let dayBefore = low.adding(days: -1)
        XCTAssertGreaterThanOrEqual(presentDirect(trips(endingBefore: dayBefore), before: dayBefore, years: 5), 913 + 30)
        XCTAssertGreaterThan(low, now.departed)
    }

    func testPresenceReminderOnlyWhenItMatters() {
        var p = profile()
        p.trips = [Trip(departed: d("2027-01-05"), returned: nil)]
        // No earlier trips: a single trip would pass the 1-year line long before presence gets low.
        XCTAssertNil(PresenceWatch.lowDay(trips: p.trips, ongoing: p.trips[0], path: .fiveYear))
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
        guard let low = PresenceWatch.lowDay(trips: [past, now], ongoing: now, path: .threeYear) else { return XCTFail("expected a day") }
        var t = now; t.returned = low
        XCTAssertLessThan(presentDirect([past, t], before: low, years: 3), 548 + 30)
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
        let past = Trip(departed: d("2023-03-01"), returned: d("2025-01-10"))      // about 680 days abroad
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        var p = profile(); p.trips = [past, now]
        let today = d("2027-01-15")
        guard let left = DepartureNotice(p, trip: now, today: today).daysLeftFiveYear else { return XCTFail("expected a number") }
        // Abroad for the days so far plus `left`, then back: still at least 913 days in the US in the 5 years before.
        let total = now.daysAbroad(today: today) + left
        func back(after days: Int) -> (CivilDate, [Trip]) {
            var t = now; t.returned = now.departed.adding(days: days + 1); return (t.returned!, [past, t])
        }
        let (r, ok) = back(after: total)
        XCTAssertGreaterThanOrEqual(presentDirect(ok, before: r, years: 5), 913)
        let (r2, late) = back(after: total + 1)
        XCTAssertLessThan(presentDirect(late, before: r2, years: 5), 913)
        XCTAssertLessThan(left, 365)
    }

    func testDepartureNoticeWithoutEarlierTripsAndForSpouses() {
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        var p = profile(); p.trips = [now]
        // No earlier trips: about 913 days abroad (half of 5 years) less the 10 so far.
        let five = DepartureNotice(p, trip: now, today: d("2027-01-15")).daysLeftFiveYear
        XCTAssertNotNil(five)
        XCTAssertTrue((890...915).contains(five ?? 0), "\(String(describing: five))")
        p.marriedToCitizen = true
        let three = DepartureNotice(p, trip: now, today: d("2027-01-15")).daysLeftThreeYear
        XCTAssertTrue((520...550).contains(three ?? 0), "\(String(describing: three))")
    }

    func testDepartureNoticeNeverNegative() {
        // Almost all of the last 5 years abroad already: nothing left.
        let past = Trip(departed: d("2022-02-01"), returned: d("2026-12-01"))
        let now = Trip(departed: d("2027-01-05"), returned: nil)
        var p = profile(); p.trips = [past, now]
        XCTAssertEqual(DepartureNotice(p, trip: now, today: d("2027-01-06")).daysLeftFiveYear, 0)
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
