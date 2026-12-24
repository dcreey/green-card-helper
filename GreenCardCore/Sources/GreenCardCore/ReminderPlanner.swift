import Foundation

/// A local notification to schedule. Pure data, so the plan is unit-tested; `NotificationScheduler` turns it into
/// a `UNNotificationRequest` with text in the user's language.
struct PlannedReminder: Hashable, Identifiable {
    enum Kind: String, Hashable {
        case addressChangeSoon, addressChangeFiveDaysLeft, addressChangeLastDays, addressChangePastDue
        case renewalOpens, renewalLastMonth
        case removalOpens, removalMonthIn, removalTwoWeeksLeft
        case age14
        case selectiveServiceStart, selectiveServiceWeekLeft
        case naturalizationWeekBefore, naturalizationOpens
        case trip150, trip170, trip335, trip355
        case reentryPermit
        case presenceLow5, presenceLow3
        case newPlaceQuestion
        case taxes
    }
    var kind: Kind
    var fireOn: CivilDate
    /// A date to quote in the text (a deadline or return-by date).
    var about: CivilDate?
    var id: String { "\(kind.rawValue)-\(fireOn)" }
}

enum ReminderPlanner {
    /// iOS keeps at most 64 pending local notifications per app; stay well under it.
    static let maxPending = 40

    /// Repeats of the address reminder after the due date, in days after it: "until they mark it done", within the cap.
    static let addressPastDueRepeats = [1, 8, 15, 29]
    /// Repeats of "Have you moved?", in days after the 5th day, while it is unanswered.
    static let newPlaceRepeats = [0, 3, 7]

    static func plan(_ p: Profile, today: CivilDate, places: PlaceWatch? = nil) -> [PlannedReminder] {
        var r: [PlannedReminder] = []
        func add(_ k: PlannedReminder.Kind, _ d: CivilDate, about: CivilDate? = nil) { r.append(PlannedReminder(kind: k, fireOn: d, about: about)) }

        if let m = p.lastMove, !p.lastMoveReported {
            let due = DeadlineCalculator.addressChangeDue(moved: m)
            add(.addressChangeSoon, m.adding(days: 1), about: due)
            add(.addressChangeFiveDaysLeft, due.adding(days: -5), about: due)
            add(.addressChangeLastDays, due.adding(days: -3), about: due)
            for n in addressPastDueRepeats { add(.addressChangePastDue, due.adding(days: n), about: due) }
        }
        if p.cardType.isConditional, p.removalPetitionFiled == nil {
            let w = DeadlineCalculator.removalWindow(expires: p.cardExpires)
            add(.removalOpens, w.lowerBound, about: w.upperBound)
            add(.removalMonthIn, w.lowerBound.adding(days: 30), about: w.upperBound)
            add(.removalTwoWeeksLeft, w.upperBound.adding(days: -14), about: w.upperBound)
        } else if !p.cardType.isConditional, p.renewalFiled == nil {
            let opens = DeadlineCalculator.renewalWindowOpens(expires: p.cardExpires)
            add(.renewalOpens, opens, about: p.cardExpires)
            add(.renewalLastMonth, p.cardExpires.adding(days: -30), about: p.cardExpires)
        }
        if let b = p.birthDate {
            if let d = DeadlineCalculator.age14Replacement(birth: b, expires: p.cardExpires) { add(.age14, d) }
            if p.selectiveServiceApplies, !p.selectiveServiceRegistered,
               let due = DeadlineCalculator.selectiveServiceDue(birth: b, arrived: p.arrivedInUS ?? p.residentSince) {
                add(.selectiveServiceStart, Swift.max(b.adding(years: 18), p.arrivedInUS ?? p.residentSince), about: due)
                add(.selectiveServiceWeekLeft, due.adding(days: -7), about: due)
            }
        }
        if let nat = NaturalizationCalculator.all(p, today: today).first {
            add(.naturalizationWeekBefore, nat.earliestFiling.adding(days: -7), about: nat.earliestFiling)
            add(.naturalizationOpens, nat.earliestFiling, about: nat.earliestFiling)
        }
        for t in p.trips {
            if t.returned == nil && t.departed <= today {
                if let low = PresenceWatch.lowDay(p, ongoing: t, path: .fiveYear, today: today) { add(.presenceLow5, low) }
                if p.marriedToCitizen, let low = PresenceWatch.lowDay(p, ongoing: t, path: .threeYear, today: today) { add(.presenceLow3, low) }
            }
            if t.returned == nil {
                let by180 = Absence.returnBy180(departed: t.departed), by1y = Absence.returnByOneYear(departed: t.departed)
                add(.trip150, t.departed.adding(days: 150), about: by180)
                add(.trip170, t.departed.adding(days: 170), about: by180)
                add(.trip335, t.departed.adding(days: 335), about: by1y)
                add(.trip355, t.departed.adding(days: 355), about: by1y)
            } else if t.isPlanned(today: today), Absence.level(t, today: today) >= .overSixMonths {
                add(.reentryPermit, t.departed.adding(days: -90), about: t.departed)
            }
        }
        if let w = places, let q = NewPlaceRule.questionDay(w) {
            for n in newPlaceRepeats { add(.newPlaceQuestion, q.adding(days: n)) }
        }
        // Federal tax returns are usually due April 15; remind on April 1.
        let april = CivilDate(today.year, 4, 1)
        add(.taxes, april > today ? april : CivilDate(today.year + 1, 4, 1))

        // Only future reminders (today's are fine if not yet past 9 a.m.; the scheduler drops past times).
        return Array(Set(r)).filter { $0.fireOn >= today }.sorted { ($0.fireOn, $0.kind.rawValue) < ($1.fireOn, $1.kind.rawValue) }
            .prefix(maxPending).map { $0 }
    }
}

/// Physical presence while abroad: at least half the period in the US before filing (913 days in 5 years, 548 in 3;
/// Policy Manual Vol. 12, Part D, Ch. 4 and Part G, Ch. 3). Counted like `NaturalizationCalculator` (DECISIONS #32):
/// only days on or after the resident-since date count (#7), and the person files on the earliest date the other rules
/// allow (`NaturalizationCalculator.beforePresence`, usually the 90-day early filing date) or on the day they come back,
/// whichever is later.
enum PresenceWatch {
    /// Warn when days in the US before the filing date come within this many days of the minimum.
    static let marginDays = 30

    /// Days in the US that count for `path` if the ongoing trip `trip` ends on `back` and the person files on `fileOn`.
    static func present(_ p: Profile, trip: Trip, back: CivilDate, path: NaturalizationPath, fileOn: CivilDate) -> Int {
        var t = trip; t.returned = back
        let others = p.trips.filter { $0.id != trip.id }
        let counter = AbroadCounter(trips: others + [t], today: back)
        return NaturalizationCalculator.daysPresent(p, counter: counter, path: path, filingOn: fileOn)
    }

    /// The day the person would file if the trip ended on `back`: the date the other rules allow, or `back` if later.
    static func filingDay(base: CivilDate, back: CivilDate) -> CivilDate { Swift.max(base, back) }

    /// Assuming the ongoing trip `ongoing` goes on, the first day of coming back (from the day after its departure up to
    /// the last day that keeps it under a year, `Absence.returnByOneYear`) on which the days in the US before the filing
    /// day (`filingDay`) fall below the minimum plus `margin`. Nil if that doesn't happen, or on the 3-year path without a
    /// citizen spouse. Not searched past the 1-year line: a trip of a year or more moves the filing date to return + 4 years
    /// 1 day (2 years 1 day), by which time presence is met, so that line is what limits the trip. Departure and return
    /// days are days in the US. Fixed for a given trip and profile, so the reminder fires once rather than every day.
    /// `margin` defaults to the reminder's 30 days; the departure notice uses 0.
    static func lowDay(_ p: Profile, ongoing: Trip, path: NaturalizationPath, today: CivilDate, margin: Int = marginDays) -> CivilDate? {
        guard let base = NaturalizationCalculator.beforePresence(p, path: path, today: today, excluding: ongoing.id)?.date
        else { return nil }
        let need = path.presenceRequired + margin
        var back = ongoing.departed.adding(days: 1)
        let stop = Absence.returnByOneYear(departed: ongoing.departed)
        while back <= stop {
            if present(p, trip: ongoing, back: back, path: path, fileOn: filingDay(base: base, back: back)) < need { return back }
            back = back.adding(days: 1)
        }
        return nil
    }
}

/// Physical presence in the departure notice, for one path (DECISIONS #32).
struct PresenceOutlook: Equatable {
    /// About how many more days abroad, from today, still leave enough days in the US to file on `fileOn`. 0 when
    /// `enoughFrom` is set.
    var daysLeft: Int
    /// The day the person could file after staying `daysLeft` more days: the earliest date the other rules allow, or the
    /// day of coming back if later. When `enoughFrom` is set, the date they could otherwise file if back tomorrow.
    var fileOn: CivilDate
    /// Set when even coming back tomorrow there aren't enough days by `fileOn`: the first day there are (no other trips).
    var enoughFrom: CivilDate?

    init?(_ p: Profile, trip: Trip, path: NaturalizationPath, today: CivilDate) {
        guard let base = NaturalizationCalculator.beforePresence(p, path: path, today: today, excluding: trip.id)?.date,
              let low = PresenceWatch.lowDay(p, ongoing: trip, path: path, today: today, margin: 0)
        else { return nil }
        let tomorrow = today.adding(days: 1)
        if low <= tomorrow {
            // Short even coming back tomorrow: the first filing day with enough days, if back tomorrow.
            daysLeft = 0
            fileOn = PresenceWatch.filingDay(base: base, back: tomorrow)
            var f = fileOn
            while PresenceWatch.present(p, trip: trip, back: tomorrow, path: path, fileOn: f) < path.presenceRequired,
                  f < fileOn.adding(years: path.years + 1) {
                f = f.adding(days: 1)
            }
            enoughFrom = f
        } else {
            // Coming back on `low` is the first day too late; the day before still works. Back on that day means abroad
            // through the day before it, so the days abroad from tomorrow on are `today.days(to: low) - 2`. Counted from
            // today, also for a trip with a planned return date (that date is ignored here).
            let back = low.adding(days: -1)
            daysLeft = today.days(to: low) - 2
            fileOn = PresenceWatch.filingDay(base: base, back: back)
            enoughFrom = nil
        }
    }
}

/// What the notice sent when the person leaves the US says (DECISIONS #31, #32). Pure data so it's unit-tested;
/// `NotificationScheduler` writes the text.
struct DepartureNotice: Equatable {
    var trip: Trip
    /// Back by this day (180 days or fewer, `Absence.returnBy180`): fine.
    var fineUntil: CivilDate
    /// Back by this day (under a year, `Absence.returnByOneYear`): after `fineUntil`, it may break continuous residence.
    /// From the next day it's a year or more: a reentry permit should have been filed before leaving.
    var underAYearUntil: CivilDate
    /// Physical presence on the 5-year path (913 days). Nil if it doesn't become short before the 1-year line.
    var fiveYear: PresenceOutlook?
    /// The same for the 3-year path (548 days), only for someone married to a US citizen.
    var threeYear: PresenceOutlook?
    var daysLeftFiveYear: Int? { fiveYear?.daysLeft }
    var daysLeftThreeYear: Int? { threeYear?.daysLeft }
    /// Neither path runs short before the 1-year line: that line, not days in the US, limits this trip.
    var oneYearLineComesFirst: Bool { fiveYear == nil && threeYear == nil }

    init(_ p: Profile, trip: Trip, today: CivilDate) {
        self.trip = trip
        fineUntil = Absence.returnBy180(departed: trip.departed)
        underAYearUntil = Absence.returnByOneYear(departed: trip.departed)
        fiveYear = PresenceOutlook(p, trip: trip, path: .fiveYear, today: today)
        threeYear = p.marriedToCitizen ? PresenceOutlook(p, trip: trip, path: .threeYear, today: today) : nil
    }

    /// Trips that are going on today (started, and no return date or one still ahead) and weren't before this change
    /// (new, or just marked "still abroad", or a planned trip the app found has started): each gets the notice once.
    static func newDepartures(before: [Trip], after: [Trip], today: CivilDate) -> [Trip] {
        func ongoing(_ t: Trip) -> Bool { t.departed <= today && (t.returned.map { $0 > today } ?? true) }
        let wasOngoing = Set(before.filter(ongoing).map(\.id))
        return after.filter { ongoing($0) && !wasOngoing.contains($0.id) }
    }
}
