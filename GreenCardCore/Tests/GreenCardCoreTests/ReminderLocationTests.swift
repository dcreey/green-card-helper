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
}
