import Foundation

struct PlannedReminder: Hashable, Identifiable {
    enum Kind: String, Hashable {
        case addressChangeSoon, addressChangeFiveDaysLeft, addressChangeLastDays, addressChangePastDue
        case renewalOpens, renewalLastMonth, removalOpens, removalMonthIn, removalTwoWeeksLeft
        case age14, selectiveServiceStart, selectiveServiceWeekLeft
        case naturalizationWeekBefore, naturalizationOpens
        case trip150, trip170, trip335, trip355, reentryPermit
        case presenceLow5, presenceLow3, newPlaceQuestion, taxes
    }
    var kind: Kind
    var fireOn: CivilDate
    var about: CivilDate?
    var id: String { "\(kind.rawValue)-\(fireOn)" }
}

enum ReminderPlanner {
    /// Stay well under iOS's 64 pending local notification cap.
    static let maxPending = 40
    static let addressPastDueRepeats = [1, 8, 15, 29]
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
            add(.renewalOpens, DeadlineCalculator.renewalWindowOpens(expires: p.cardExpires), about: p.cardExpires)
            add(.renewalLastMonth, p.cardExpires.adding(days: -30), about: p.cardExpires)
        }
        if let b = p.birthDate {
            if let d = DeadlineCalculator.age14Replacement(birth: b, expires: p.cardExpires), d >= p.residentSince { add(.age14, d) }
            let arrived = p.arrivedInUS ?? p.residentSince
            if p.selectiveServiceApplies, !p.selectiveServiceRegistered,
               let due = DeadlineCalculator.selectiveServiceDue(birth: b, arrived: arrived) {
                add(.selectiveServiceStart, Swift.max(b.adding(years: 18), arrived), about: due)
                add(.selectiveServiceWeekLeft, due.adding(days: -7), about: due)
            }
        }
        if let nat = NaturalizationCalculator.all(p, today: today).first {
            add(.naturalizationWeekBefore, nat.earliestFiling.adding(days: -7), about: nat.earliestFiling)
            add(.naturalizationOpens, nat.earliestFiling, about: nat.earliestFiling)
        }
        for t in p.trips {
            if t.isOngoing(today: today) {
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
        let april = CivilDate(today.year, 4, 1)
        add(.taxes, april > today ? april : CivilDate(today.year + 1, 4, 1))

        return Array(Set(r)).filter { $0.fireOn >= today }
            .sorted { ($0.fireOn, $0.kind.rawValue) < ($1.fireOn, $1.kind.rawValue) }
            .prefix(maxPending).map { $0 }
    }
}

enum PresenceWatch {
    static let marginDays = 30

    static func present(_ p: Profile, trip: Trip, back: CivilDate, path: NaturalizationPath, fileOn: CivilDate) -> Int {
        var t = trip; t.returned = back
        let counter = AbroadCounter(trips: p.trips.filter { $0.id != trip.id } + [t], today: back)
        return NaturalizationCalculator.daysPresent(p, counter: counter, path: path, filingOn: fileOn)
    }

    /// First return day (up to the 1-year line) where US presence before filing drops below `presenceRequired + margin`.
    static func lowDay(_ p: Profile, ongoing: Trip, path: NaturalizationPath, today: CivilDate, margin: Int = marginDays) -> CivilDate? {
        guard let base = NaturalizationCalculator.beforePresence(p, path: path, today: today, excluding: ongoing.id)?.date else { return nil }
        let need = path.presenceRequired + margin, stop = Absence.returnByOneYear(departed: ongoing.departed)
        var back = ongoing.departed.adding(days: 1)
        while back <= stop {
            if present(p, trip: ongoing, back: back, path: path, fileOn: Swift.max(base, back)) < need { return back }
            back = back.adding(days: 1)
        }
        return nil
    }
}

struct PresenceOutlook: Equatable {
    var daysLeft: Int
    var fileOn: CivilDate
    var enoughFrom: CivilDate?

    init?(_ p: Profile, trip: Trip, path: NaturalizationPath, today: CivilDate) {
        guard let base = NaturalizationCalculator.beforePresence(p, path: path, today: today, excluding: trip.id)?.date,
              let low = PresenceWatch.lowDay(p, ongoing: trip, path: path, today: today, margin: 0)
        else { return nil }
        let tomorrow = today.adding(days: 1)
        if low <= tomorrow {
            daysLeft = 0
            fileOn = Swift.max(base, tomorrow)
            var f = fileOn
            while PresenceWatch.present(p, trip: trip, back: tomorrow, path: path, fileOn: f) < path.presenceRequired,
                  f < fileOn.adding(years: path.years + 1) { f = f.adding(days: 1) }
            enoughFrom = f
        } else {
            // Returning on `low - 1` means abroad through `low - 2`, so days abroad from tomorrow on = `low - today - 2`.
            daysLeft = today.days(to: low) - 2
            fileOn = Swift.max(base, low.adding(days: -1))
            enoughFrom = nil
        }
    }
}

struct DepartureNotice: Equatable {
    var trip: Trip
    var fineUntil, underAYearUntil: CivilDate
    var fiveYear, threeYear: PresenceOutlook?
    var daysLeftFiveYear: Int? { fiveYear?.daysLeft }
    var daysLeftThreeYear: Int? { threeYear?.daysLeft }
    var oneYearLineComesFirst: Bool { fiveYear == nil && threeYear == nil }

    init(_ p: Profile, trip: Trip, today: CivilDate) {
        self.trip = trip
        fineUntil = Absence.returnBy180(departed: trip.departed)
        underAYearUntil = Absence.returnByOneYear(departed: trip.departed)
        fiveYear = PresenceOutlook(p, trip: trip, path: .fiveYear, today: today)
        threeYear = p.marriedToCitizen ? PresenceOutlook(p, trip: trip, path: .threeYear, today: today) : nil
    }

    static func newDepartures(before: [Trip], after: [Trip], today: CivilDate) -> [Trip] {
        func ongoing(_ t: Trip) -> Bool { t.departed <= today && (t.returned.map { $0 > today } ?? true) }
        let wasOngoing = Set(before.filter(ongoing).map(\.id))
        return after.filter { ongoing($0) && !wasOngoing.contains($0.id) }
    }
}
