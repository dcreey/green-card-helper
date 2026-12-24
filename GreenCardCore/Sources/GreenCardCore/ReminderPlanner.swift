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
                if let low = PresenceWatch.lowDay(trips: p.trips, ongoing: t, path: .fiveYear) { add(.presenceLow5, low) }
                if p.marriedToCitizen, let low = PresenceWatch.lowDay(trips: p.trips, ongoing: t, path: .threeYear) { add(.presenceLow3, low) }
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
/// Policy Manual Vol. 12, Part D, Ch. 4 and Part G, Ch. 3).
enum PresenceWatch {
    /// Warn when days in the US in the period before a day come within this many days of the minimum.
    static let marginDays = 30

    /// Assuming the ongoing trip `ongoing` goes on, the first day (from its departure, up to 2 years) on which the days in
    /// the US in the 5 (or 3) years before that day fall below the minimum plus `marginDays`: from then on, filing that day
    /// would be close to failing physical presence. Nil if it doesn't happen. Counted the USCIS way (departure and return
    /// days are days in the US). Fixed for a given trip, so the reminder fires once rather than every day.
    /// `margin` and `withinYears` default to the reminder's (30 days, 2 years); the departure notice uses 0 and 5.
    static func lowDay(trips: [Trip], ongoing: Trip, path: NaturalizationPath, margin: Int = marginDays, withinYears: Int = 2) -> CivilDate? {
        let others = trips.filter { $0.id != ongoing.id }
        let need = path.presenceRequired + margin
        var x = ongoing.departed.adding(days: 1)
        let stop = ongoing.departed.adding(years: withinYears)
        while x <= stop {
            // The trip, still going on, counted as abroad through the day before x.
            var t = ongoing; t.returned = x
            let counter = AbroadCounter(trips: others + [t], today: x)
            let start = x.adding(years: -path.years), end = x.adding(days: -1)
            let present = start.days(to: x) - counter.daysAbroad(from: start, to: end)
            if present < need { return x }
            x = x.adding(days: 1)
        }
        return nil
    }
}

/// What the notice sent when the person leaves the US says (DECISIONS #31). Pure data so it's unit-tested;
/// `NotificationScheduler` writes the text.
struct DepartureNotice: Equatable {
    var trip: Trip
    /// Back by this day (180 days or fewer, `Absence.returnBy180`): fine.
    var fineUntil: CivilDate
    /// Back by this day (under a year, `Absence.returnByOneYear`): after `fineUntil`, it may break continuous residence.
    /// From the next day it's a year or more: a reentry permit should have been filed before leaving.
    var underAYearUntil: CivilDate
    /// About how many more days abroad, from today, until the days in the US in the 5 years before coming back would be
    /// under 913 (`PresenceWatch.lowDay` with no margin). Nil if that doesn't happen within 5 years of leaving.
    var daysLeftFiveYear: Int?
    /// The same for 548 days in 3 years, only for someone married to a US citizen.
    var daysLeftThreeYear: Int?

    init(_ p: Profile, trip: Trip, today: CivilDate) {
        self.trip = trip
        fineUntil = Absence.returnBy180(departed: trip.departed)
        underAYearUntil = Absence.returnByOneYear(departed: trip.departed)
        func left(_ path: NaturalizationPath) -> Int? {
            guard let low = PresenceWatch.lowDay(trips: p.trips, ongoing: trip, path: path, margin: 0, withinYears: 5) else { return nil }
            // On `low` (abroad through the day before) the count is first under the minimum; the day before, abroad one day
            // less, it's still met. So this trip can have `departed.days(to: low) - 2` days abroad.
            // Days abroad so far, also for a trip with a planned return date (`daysAbroad` would count it to the end).
            let soFar = Swift.max(0, trip.departed.days(to: today))
            return Swift.max(0, trip.departed.days(to: low) - 2 - soFar)
        }
        daysLeftFiveYear = left(.fiveYear)
        daysLeftThreeYear = p.marriedToCitizen ? left(.threeYear) : nil
    }

    /// Trips that are going on today (started, and no return date or one still ahead) and weren't before this change
    /// (new, or just marked "still abroad", or a planned trip the app found has started): each gets the notice once.
    static func newDepartures(before: [Trip], after: [Trip], today: CivilDate) -> [Trip] {
        func ongoing(_ t: Trip) -> Bool { t.departed <= today && (t.returned.map { $0 > today } ?? true) }
        let wasOngoing = Set(before.filter(ongoing).map(\.id))
        return after.filter { ongoing($0) && !wasOngoing.contains($0.id) }
    }
}
