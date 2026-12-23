import Foundation

/// A local notification to schedule. Pure data, so the plan is unit-tested; `NotificationScheduler` turns it into
/// a `UNNotificationRequest` with text in the user's language.
struct PlannedReminder: Hashable, Identifiable {
    enum Kind: String, Hashable {
        case addressChangeSoon, addressChangeLastDays
        case renewalOpens, renewalLastMonth
        case removalOpens, removalMonthIn, removalTwoWeeksLeft
        case age14
        case selectiveServiceStart, selectiveServiceWeekLeft
        case naturalizationWeekBefore, naturalizationOpens
        case trip150, trip170, trip335, trip355
        case reentryPermit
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

    static func plan(_ p: Profile, today: CivilDate) -> [PlannedReminder] {
        var r: [PlannedReminder] = []
        func add(_ k: PlannedReminder.Kind, _ d: CivilDate, about: CivilDate? = nil) { r.append(PlannedReminder(kind: k, fireOn: d, about: about)) }

        if let m = p.lastMove, !p.lastMoveReported {
            let due = DeadlineCalculator.addressChangeDue(moved: m)
            add(.addressChangeSoon, m.adding(days: 1), about: due)
            add(.addressChangeLastDays, due.adding(days: -3), about: due)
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
            if t.returned == nil {
                let by180 = Absence.returnBy180(departed: t.departed), by1y = Absence.returnByOneYear(departed: t.departed)
                add(.trip150, t.departed.adding(days: 150), about: by180)
                add(.trip170, t.departed.adding(days: 170), about: by180)
                add(.trip335, t.departed.adding(days: 335), about: by1y)
                add(.trip355, t.departed.adding(days: 355), about: by1y)
            } else if t.isPlanned(today: today), Absence.level(daysAbroad: t.daysAbroad(today: today)) >= .overSixMonths {
                add(.reentryPermit, t.departed.adding(days: -90), about: t.departed)
            }
        }
        // Federal tax returns are usually due April 15; remind on April 1.
        let april = CivilDate(today.year, 4, 1)
        add(.taxes, april > today ? april : CivilDate(today.year + 1, 4, 1))

        // Only future reminders (today's are fine if not yet past 9 a.m.; the scheduler drops past times).
        return Array(Set(r)).filter { $0.fireOn >= today }.sorted { ($0.fireOn, $0.kind.rawValue) < ($1.fireOn, $1.kind.rawValue) }
            .prefix(maxPending).map { $0 }
    }
}
