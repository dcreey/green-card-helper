import XCTest
@testable import GreenCardCore

private func d(_ s: String) -> CivilDate { CivilDate(iso: s)! }

final class DeadlineTests: XCTestCase {
    let today = d("2026-12-22")

    func testAddressChangeTenDays() {
        XCTAssertEqual(DeadlineCalculator.addressChangeDue(moved: d("2026-12-22")), d("2027-01-01"))
        XCTAssertEqual(DeadlineCalculator.addressChangeDue(moved: d("2024-02-25")), d("2024-03-06"))
        XCTAssertEqual(DeadlineCalculator.addressChangeDue(moved: d("2023-02-25")), d("2023-03-07"))
    }

    func testRenewalWindowSixMonths() {
        XCTAssertEqual(DeadlineCalculator.renewalWindowOpens(expires: d("2027-06-15")), d("2026-12-15"))
        // August 31: six months after February 28 is only August 28, so the window opens March 1.
        XCTAssertEqual(DeadlineCalculator.renewalWindowOpens(expires: d("2026-08-31")), d("2026-03-01"))
        // In a leap year Feb 29 + 6 months = Aug 29 < Aug 31 as well.
        XCTAssertEqual(DeadlineCalculator.renewalWindowOpens(expires: d("2024-08-31")), d("2024-03-01"))
        // February 28 (non-leap): August 28 + 6 months = Feb 28.
        XCTAssertEqual(DeadlineCalculator.renewalWindowOpens(expires: d("2025-02-28")), d("2024-08-28"))
        // Property: the opening day reaches expiry in 6 months, the day before doesn't.
        for s in ["2026-01-31", "2026-03-31", "2026-05-31", "2026-10-31", "2028-02-29", "2027-12-31"] {
            let open = DeadlineCalculator.renewalWindowOpens(expires: d(s))
            XCTAssertGreaterThanOrEqual(open.adding(months: 6), d(s), s)
            XCTAssertLessThan(open.adding(days: -1).adding(months: 6), d(s), s)
        }
    }

    func testRemovalWindowNinetyDays() {
        let w = DeadlineCalculator.removalWindow(expires: d("2027-03-01"))
        XCTAssertEqual(w.lowerBound, d("2026-12-01"))
        XCTAssertEqual(w.upperBound, d("2027-02-28"))
        XCTAssertEqual(w.lowerBound.days(to: w.upperBound) + 1, 90, "exactly 90 days")
        let leap = DeadlineCalculator.removalWindow(expires: d("2028-03-01"))
        XCTAssertEqual(leap.lowerBound, d("2027-12-02"))
        XCTAssertEqual(leap.upperBound, d("2028-02-29"))
    }

    func testExtensions() {
        XCTAssertEqual(DeadlineCalculator.i751ExtendedTo(expires: d("2027-03-01")), d("2031-03-01"))
        XCTAssertEqual(DeadlineCalculator.i90ExtendedTo(expires: d("2027-03-31")), d("2030-03-31"))
    }

    func testSelectiveService() {
        let birth = d("2008-11-05")
        // Living in the US before 18: 30 days after the 18th birthday.
        XCTAssertEqual(DeadlineCalculator.selectiveServiceDue(birth: birth, arrived: d("2015-01-01")), d("2026-12-05"))
        // Arrived at 20: 30 days after arriving.
        XCTAssertEqual(DeadlineCalculator.selectiveServiceDue(birth: birth, arrived: d("2028-12-31")), d("2029-01-30"))
        // Arrived at 26 or older: doesn't apply.
        XCTAssertNil(DeadlineCalculator.selectiveServiceDue(birth: birth, arrived: d("2034-11-05")))
        // Arrived days before turning 26: capped at the day before the 26th birthday.
        XCTAssertEqual(DeadlineCalculator.selectiveServiceDue(birth: birth, arrived: d("2034-10-20")), d("2034-11-04"))
    }

    func testSelectiveServiceAgeBands() {
        let birth = d("1995-03-10")
        XCTAssertEqual(DeadlineCalculator.selectiveServiceAgeBand(birth: birth, on: d("2021-03-09")), .under26)
        XCTAssertEqual(DeadlineCalculator.selectiveServiceAgeBand(birth: birth, on: d("2021-03-10")), .from26to31)
        XCTAssertEqual(DeadlineCalculator.selectiveServiceAgeBand(birth: birth, on: d("2026-03-10")), .from26to31)
        XCTAssertEqual(DeadlineCalculator.selectiveServiceAgeBand(birth: birth, on: d("2026-03-11")), .over31)
    }

    func testAge14() {
        XCTAssertEqual(DeadlineCalculator.age14Replacement(birth: d("2013-04-02"), expires: d("2033-01-01")), d("2027-04-02"))
        XCTAssertNil(DeadlineCalculator.age14Replacement(birth: d("2013-04-02"), expires: d("2029-04-01")), "expires before 16")
        XCTAssertEqual(DeadlineCalculator.age14Replacement(birth: d("2013-04-02"), expires: d("2029-04-02")), d("2027-04-02"))
    }

    func testAllForTenYearCard() {
        var p = Profile(residentSince: d("2017-06-01"), cardExpires: d("2027-06-01"))
        p.lastMove = d("2026-12-20")
        let all = DeadlineCalculator.all(p, today: today)
        XCTAssertEqual(all.first { $0.kind == .addressChange }?.due, d("2026-12-30"))
        XCTAssertTrue(all.contains { $0.kind == .cardRenewal && $0.opens == d("2026-12-01") })
        XCTAssertTrue(all.contains { $0.kind == .naturalization })
        XCTAssertFalse(all.contains { $0.kind == .removeConditions })
        p.lastMoveReported = true
        p.renewalFiled = d("2026-12-21")
        let after = DeadlineCalculator.all(p, today: today)
        XCTAssertFalse(after.contains { $0.kind == .addressChange || $0.kind == .cardRenewal })
    }

    func testAllForConditionalCard() {
        var p = Profile(cardType: .conditionalMarriage, residentSince: d("2025-03-01"), cardExpires: d("2027-03-01"))
        var all = DeadlineCalculator.all(p, today: today)
        let r = all.first { $0.kind == .removeConditions }
        XCTAssertEqual(r?.opens, d("2026-12-01"))
        XCTAssertEqual(r?.ruleID, "remove-conditions-marriage")
        XCTAssertFalse(all.contains { $0.kind == .cardRenewal })
        p.cardType = .conditionalInvestor
        all = DeadlineCalculator.all(p, today: today)
        XCTAssertEqual(all.first { $0.kind == .removeConditions }?.ruleID, "remove-conditions-investor")
    }

    func testTripDeadlines() {
        var p = Profile(residentSince: d("2020-01-01"), cardExpires: d("2030-01-01"))
        p.trips = [Trip(departed: d("2026-12-01"), returned: nil),
                   Trip(departed: d("2027-06-01"), returned: d("2028-01-15"))] // planned, 227 days abroad
        let all = DeadlineCalculator.all(p, today: today)
        XCTAssertEqual(all.first { $0.kind == .tripReturn180 }?.opens, d("2027-05-31"))
        XCTAssertEqual(all.first { $0.kind == .tripReturnOneYear }?.opens, d("2027-12-01"))
        XCTAssertEqual(all.first { $0.kind == .reentryPermit }?.opens, d("2027-03-03"))
    }

    func testSortedByKeyDate() {
        var p = Profile(residentSince: d("2017-06-01"), cardExpires: d("2027-06-01"))
        p.lastMove = d("2026-12-20")
        let all = DeadlineCalculator.all(p, today: today)
        let keys = all.map { $0.keyDate(today: today) }
        XCTAssertEqual(keys, keys.sorted())
    }
}

final class ReminderTests: XCTestCase {
    let today = d("2026-12-22")

    func testAddressReminders() {
        var p = Profile(residentSince: d("2017-06-01"), cardExpires: d("2035-06-01"))
        p.lastMove = d("2026-12-21")
        let plan = ReminderPlanner.plan(p, today: today)
        XCTAssertTrue(plan.contains(PlannedReminder(kind: .addressChangeSoon, fireOn: d("2026-12-22"), about: d("2026-12-31"))))
        XCTAssertTrue(plan.contains(PlannedReminder(kind: .addressChangeLastDays, fireOn: d("2026-12-28"), about: d("2026-12-31"))))
    }

    func testRemovalReminders() {
        let p = Profile(cardType: .conditionalMarriage, residentSince: d("2025-06-01"), cardExpires: d("2027-06-01"))
        let kinds = ReminderPlanner.plan(p, today: today).filter { [.removalOpens, .removalMonthIn, .removalTwoWeeksLeft].contains($0.kind) }
        XCTAssertEqual(kinds.map(\.fireOn), [d("2027-03-03"), d("2027-04-02"), d("2027-05-17")])
    }

    func testNoPastRemindersAndCapped() {
        var p = Profile(residentSince: d("2010-01-01"), cardExpires: d("2020-01-01"))
        p.trips = (0..<30).map { Trip(departed: d("2027-01-01").adding(days: $0 * 400), returned: nil) }
        let plan = ReminderPlanner.plan(p, today: today)
        XCTAssertTrue(plan.allSatisfy { $0.fireOn >= today })
        XCTAssertLessThanOrEqual(plan.count, ReminderPlanner.maxPending)
        XCTAssertEqual(plan.map(\.fireOn), plan.map(\.fireOn).sorted())
    }

    func testTaxReminderNextApril() {
        let p = Profile(residentSince: d("2017-06-01"), cardExpires: d("2035-06-01"))
        XCTAssertTrue(ReminderPlanner.plan(p, today: today).contains { $0.kind == .taxes && $0.fireOn == d("2027-04-01") })
        XCTAssertTrue(ReminderPlanner.plan(p, today: d("2027-03-01")).contains { $0.kind == .taxes && $0.fireOn == d("2027-04-01") })
    }

    func testOngoingTripReminders() {
        var p = Profile(residentSince: d("2017-06-01"), cardExpires: d("2035-06-01"))
        p.trips = [Trip(departed: d("2026-12-01"), returned: nil)]
        let plan = ReminderPlanner.plan(p, today: today)
        XCTAssertTrue(plan.contains(PlannedReminder(kind: .trip170, fireOn: d("2027-05-20"), about: d("2027-05-31"))))
        XCTAssertTrue(plan.contains(PlannedReminder(kind: .trip355, fireOn: d("2027-11-21"), about: d("2027-12-01"))))
    }
}

final class RuleBookTests: XCTestCase {
    func testRulesLoadWithSourcesAndBothLanguages() throws {
        let book = RuleBook.load()
        XCTAssertGreaterThanOrEqual(book.rules.count, 15)
        XCTAssertEqual(Set(book.rules.map(\.id)).count, book.rules.count, "unique ids")
        for r in book.rules {
            XCTAssertFalse(r.sources.isEmpty, r.id)
            XCTAssertTrue(r.sources.allSatisfy { $0.url.scheme == "https" }, r.id)
            XCTAssertTrue(r.sources.contains { $0.verified }, "\(r.id) needs at least one verified source")
            XCTAssertNotNil(CivilDate(iso: r.lastChecked), r.id)
            XCTAssertFalse(r.citation.isEmpty, r.id)
            for t in [r.en, r.es] { XCTAssertFalse(t.title.isEmpty || t.summary.isEmpty || t.body.isEmpty, r.id) }
            XCTAssertNotEqual(r.en.body, r.es.body, "\(r.id) Spanish text missing")
        }
    }

    func testEveryDeadlineRuleExists() {
        let book = RuleBook.load()
        for id in ["address-change", "card-renewal", "remove-conditions-marriage", "remove-conditions-investor", "age-14",
                   "selective-service", "naturalization-5-year", "naturalization-3-year", "reentry-permit", "travel-180-days", "travel-one-year"] {
            XCTAssertNotNil(book.rule(id), id)
        }
    }
}
