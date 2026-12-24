import Foundation

/// How long a trip is, for the border and continuous-residence thresholds.
///
/// These use **elapsed days** (return date minus departure date), not the USCIS physical-presence count (which treats
/// the departure and return days as days in the US). Elapsed days are one more than days abroad, so every warning and
/// "return by" date comes a day *earlier*: the safe direction while a lawyer confirms how each threshold is counted.
/// Physical presence and its 913/548-day totals keep the USCIS count (`Trip.daysAbroad`). See DECISIONS.md.
enum Absence {
    enum Level: Int, Comparable {
        case none, overSixMonths, oneYearOrMore
        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    /// - "1 year or more": the return date is on or after the 1-year anniversary of departure (8 CFR 211.1(a)(2) allows
    ///   the card only after an absence of *less than* 1 year; INA 316(b)).
    /// - "Over 180 days / more than 6 months": more than 180 elapsed days (INA 101(a)(13)(C)(ii): "in excess of 180 days";
    ///   6 calendar months is always at least 181 days, so this warns no later than the 6-month presumption).
    static func level(_ trip: Trip, today: CivilDate) -> Level {
        let end = trip.returned ?? today
        if end >= trip.departed.adding(years: 1) { return .oneYearOrMore }
        if trip.departed.days(to: end) > 180 { return .overSixMonths }
        return .none
    }

    /// The last day you can come back and stay under each threshold.
    static func returnBy180(departed: CivilDate) -> CivilDate { departed.adding(days: 180) }
    static func returnByOneYear(departed: CivilDate) -> CivilDate { departed.adding(years: 1).adding(days: -1) }
}

/// Counts days abroad over any range of dates, merging overlapping trips so no day is counted twice.
struct AbroadCounter {
    private let ranges: [ClosedRange<CivilDate>]

    /// An ongoing trip is counted as ending today, so future days count as days in the US.
    init(trips: [Trip], today: CivilDate) {
        let sorted = trips.compactMap { $0.abroadRange(today: today) }.sorted { $0.lowerBound < $1.lowerBound }
        var merged: [ClosedRange<CivilDate>] = []
        for r in sorted {
            if let last = merged.last, r.lowerBound <= last.upperBound.adding(days: 1) {
                merged[merged.count - 1] = last.lowerBound...Swift.max(last.upperBound, r.upperBound)
            } else {
                merged.append(r)
            }
        }
        ranges = merged
    }

    /// Days abroad between `from` and `to`, both included.
    func daysAbroad(from: CivilDate, to: CivilDate) -> Int {
        guard from <= to else { return 0 }
        var total = 0
        for r in ranges {
            let lo = Swift.max(r.lowerBound, from), hi = Swift.min(r.upperBound, to)
            if lo <= hi { total += lo.days(to: hi) + 1 }
        }
        return total
    }
}

enum NaturalizationPath: String, Codable, CaseIterable {
    /// INA 316(a): 5 years as a permanent resident.
    case fiveYear
    /// INA 319(a): 3 years as a permanent resident, married to and living with a US citizen for those 3 years.
    case threeYear

    var years: Int { self == .fiveYear ? 5 : 3 }
    /// Physical presence: at least half the period. USCIS: 913 days (30 months) or 548 days (18 months).
    var presenceRequired: Int { self == .fiveYear ? 913 : 548 }
    /// After an absence of 1 year or more (Policy Manual Vol. 12, Part D, Ch. 3, Table 2).
    var afterLongAbsenceWithPresumption: (years: Int, months: Int, days: Int) { self == .fiveYear ? (4, 0, 1) : (2, 0, 1) }
    var afterLongAbsenceSafe: (years: Int, months: Int, days: Int) { self == .fiveYear ? (4, 6, 0) : (2, 6, 0) }
}

/// What set the earliest date.
enum LimitingFactor: Equatable {
    /// The 90-day early filing window before the 5- or 3-year anniversary (INA 334(a), 8 CFR 334.2(b)).
    case earlyFilingWindow
    /// 3 years of marriage (living in marital union) must be complete on the filing date.
    case marriage
    /// The spouse must have been a citizen for the 3 years before filing.
    case spouseCitizenship
    /// A trip of 1 year or more broke continuous residence.
    case longAbsence
    /// Not enough days in the US yet.
    case physicalPresence
}

enum NaturalizationWarning: Hashable {
    /// A trip of more than 6 months but less than a year in the statutory period: USCIS presumes a break; it can be rebutted.
    case presumedBreak(daysAbroad: Int, departed: CivilDate)
    /// A trip of a year or more: continuous residence is broken (unless an N-400 filed under N-470 rules applies).
    case brokenResidence(daysAbroad: Int, departed: CivilDate)
    /// The earliest date assumes the person, who is abroad now, returns tomorrow.
    case currentlyAbroad
    /// 3 months in the state: not met by the earliest date (for early filers USCIS may look at the 3 months before the interview).
    case stateResidence(metOn: CivilDate)
    case noStateDate
}

struct NaturalizationResult: Equatable {
    let path: NaturalizationPath
    /// Resident since + 5 (or 3) years: when the residence period is complete.
    let anniversary: CivilDate
    /// Anniversary minus 90 days: the first day the N-400 may be filed under the early filing rule.
    let earlyFilingDate: CivilDate
    /// The earliest date this app calculates, after every rule it knows.
    let earliestFiling: CivilDate
    let limitingFactor: LimitingFactor
    /// After a trip of a year or more: the date that avoids having to rebut the presumption of a break (4 years 6 months).
    let dateWithoutPresumption: CivilDate?
    let presenceRequired: Int
    /// Days in the US in the period before `earliestFiling`.
    let presenceAtEarliest: Int
    let warnings: [NaturalizationWarning]
}

enum NaturalizationCalculator {
    /// Earliest N-400 filing date under `path`, or nil when the path doesn't apply (3-year path without a citizen spouse).
    ///
    /// Steps (each from a source in rules.json):
    /// 1. Anniversary = resident since + N years; early filing = anniversary − 90 days (Policy Manual Vol. 12, Part D, Ch. 6:
    ///    a June 10, 2010 anniversary gives March 12, 2010).
    /// 2. 3-year path: also 3 full years of marriage and of the spouse's citizenship by the filing date (Vol. 12, Part G, Ch. 3).
    /// 3. A trip of 1 year or more (return on or after the departure anniversary): no earlier than return + 4 years and 1 day (2 years and 1 day on the 3-year path);
    ///    the 90-day early filing is **not** applied to this date (no source says it is).
    /// 4. Physical presence: days in the US in the N years before filing, counted only from the resident-since date,
    ///    must reach 913 (548). If not, the date moves later until they do (assuming no trips beyond those entered).
    static func compute(_ p: Profile, path: NaturalizationPath, today: CivilDate) -> NaturalizationResult? {
        let n = path.years
        let anniversary = p.residentSince.adding(years: n)
        let early = anniversary.adding(days: -90)
        if path == .threeYear, p.marriedSince == nil { return nil }
        guard let before = beforePresence(p, path: path, today: today) else { return nil }
        var earliest = before.date
        var factor = before.factor
        var withoutPresumption = before.withoutPresumption
        let trips = countedTrips(p, today: today)
        let abroadNow = trips.contains { $0.returned == nil && $0.departed <= today }

        let counter = AbroadCounter(trips: trips, today: today)
        func presence(filingOn f: CivilDate) -> Int { daysPresent(p, counter: counter, path: path, filingOn: f) }
        var present = presence(filingOn: earliest)
        var guardDays = 0
        while present < path.presenceRequired && guardDays < 366 * 12 {
            earliest = earliest.adding(days: 1)
            present = presence(filingOn: earliest)
            factor = .physicalPresence
            guardDays += 1
        }
        if let w = withoutPresumption, w <= earliest { withoutPresumption = nil }

        // Warnings: absences inside the statutory period that ends on the earliest date.
        var warnings: [NaturalizationWarning] = []
        let windowStart = earliest.adding(years: -n)
        for t in trips.sorted(by: { $0.departed < $1.departed }) {
            guard let r = t.abroadRange(today: today), r.upperBound >= windowStart, r.lowerBound < earliest else { continue }
            let days = t.daysAbroad(today: today)
            switch Absence.level(t, today: today) {
            case .oneYearOrMore: warnings.append(.brokenResidence(daysAbroad: days, departed: t.departed))
            case .overSixMonths: warnings.append(.presumedBreak(daysAbroad: days, departed: t.departed))
            case .none: break
            }
        }
        if abroadNow { warnings.append(.currentlyAbroad) }
        if let st = p.livingInStateSince {
            let met = st.adding(months: 3)
            if met > earliest { warnings.append(.stateResidence(metOn: met)) }
        } else {
            warnings.append(.noStateDate)
        }

        return NaturalizationResult(path: path, anniversary: anniversary, earlyFilingDate: early, earliestFiling: earliest,
                                    limitingFactor: factor, dateWithoutPresumption: withoutPresumption,
                                    presenceRequired: path.presenceRequired, presenceAtEarliest: present, warnings: warnings)
    }

    /// Trips that count: those with days abroad after permanent residence began.
    static func countedTrips(_ p: Profile, today: CivilDate) -> [Trip] {
        p.trips.filter { t in (t.returned ?? today) > p.residentSince }
    }

    /// Days in the US that count toward physical presence when filing on `f`: the N years before `f`, but only from the
    /// resident-since date (DECISIONS #7), less the days abroad in `counter`.
    static func daysPresent(_ p: Profile, counter: AbroadCounter, path: NaturalizationPath, filingOn f: CivilDate) -> Int {
        let start = Swift.max(f.adding(years: -path.years), p.residentSince)
        let end = f.adding(days: -1)
        guard start <= end else { return 0 }
        return start.days(to: end) + 1 - counter.daysAbroad(from: start, to: end)
    }

    /// Steps 1–3 of `compute`: the earliest date before the physical-presence step (the early filing window; on the
    /// 3-year path the marriage and spouse's-citizenship dates where known; trips of a year or more). Trips with the id
    /// `excluding` are left out (`PresenceWatch` varies the length of the ongoing trip itself). Nil on the 3-year path
    /// without a citizen spouse.
    static func beforePresence(_ p: Profile, path: NaturalizationPath, today: CivilDate, excluding: UUID? = nil)
        -> (date: CivilDate, factor: LimitingFactor, withoutPresumption: CivilDate?)? {
        var earliest = p.residentSince.adding(years: path.years).adding(days: -90)
        var factor = LimitingFactor.earlyFilingWindow
        if path == .threeYear {
            guard p.marriedToCitizen else { return nil }
            if let married = p.marriedSince {
                let m = married.adding(years: 3)
                if m > earliest { earliest = m; factor = .marriage }
            }
            if let sc = p.spouseCitizenSince {
                let s = sc.adding(years: 3)
                if s > earliest { earliest = s; factor = .spouseCitizenship }
            }
        }
        var withoutPresumption: CivilDate?
        for t in countedTrips(p, today: today) where t.id != excluding {
            guard Absence.level(t, today: today) == .oneYearOrMore else { continue }
            let back = t.returned ?? today.adding(days: 1)
            let a = path.afterLongAbsenceWithPresumption, s = path.afterLongAbsenceSafe
            let afterBreak = back.adding(years: a.years).adding(months: a.months).adding(days: a.days)
            let safe = back.adding(years: s.years).adding(months: s.months).adding(days: s.days)
            if afterBreak > earliest { earliest = afterBreak; factor = .longAbsence }
            withoutPresumption = Swift.max(withoutPresumption ?? safe, safe)
        }
        return (earliest, factor, withoutPresumption)
    }

    /// The paths that apply, earliest first.
    static func all(_ p: Profile, today: CivilDate) -> [NaturalizationResult] {
        NaturalizationPath.allCases.compactMap { compute(p, path: $0, today: today) }
            .sorted { $0.earliestFiling < $1.earliestFiling }
    }
}
