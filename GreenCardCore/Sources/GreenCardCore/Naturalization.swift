import Foundation

/// Thresholds use elapsed days (not USCIS physical-presence days) so warnings err a day early (see DECISIONS.md).
enum Absence {
    enum Level: Int, Comparable {
        case none, overSixMonths, oneYearOrMore
        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    static func level(_ trip: Trip, today: CivilDate) -> Level {
        let end = trip.returned ?? today
        if end >= trip.departed.adding(years: 1) { return .oneYearOrMore }
        return trip.departed.days(to: end) > 180 ? .overSixMonths : .none
    }

    static func returnBy180(departed: CivilDate) -> CivilDate { departed.adding(days: 180) }
    static func returnByOneYear(departed: CivilDate) -> CivilDate { departed.adding(years: 1).adding(days: -1) }
}

/// Counts days abroad across merged ranges so overlapping trips never double-count.
struct AbroadCounter {
    private let ranges: [ClosedRange<CivilDate>]

    init(trips: [Trip], today: CivilDate) {
        var merged: [ClosedRange<CivilDate>] = []
        for r in trips.compactMap({ $0.abroadRange(today: today) }).sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = merged.last, r.lowerBound <= last.upperBound.adding(days: 1) {
                merged[merged.count - 1] = last.lowerBound...Swift.max(last.upperBound, r.upperBound)
            } else {
                merged.append(r)
            }
        }
        ranges = merged
    }

    func daysAbroad(from: CivilDate, to: CivilDate) -> Int {
        guard from <= to else { return 0 }
        return ranges.reduce(0) { total, r in
            let lo = Swift.max(r.lowerBound, from), hi = Swift.min(r.upperBound, to)
            return total + (lo <= hi ? lo.days(to: hi) + 1 : 0)
        }
    }
}

enum NaturalizationPath: String, Codable, CaseIterable {
    case fiveYear, threeYear

    var years: Int { self == .fiveYear ? 5 : 3 }
    var presenceRequired: Int { self == .fiveYear ? 913 : 548 }
}

enum LimitingFactor: Equatable {
    case earlyFilingWindow, marriage, spouseCitizenship, longAbsence, physicalPresence
}

enum NaturalizationWarning: Hashable {
    case presumedBreak(daysAbroad: Int, departed: CivilDate)
    case brokenResidence(daysAbroad: Int, departed: CivilDate)
    case currentlyAbroad
    case stateResidence(metOn: CivilDate)
    case noStateDate
}

struct NaturalizationResult: Equatable {
    let path: NaturalizationPath
    let anniversary, earlyFilingDate, earliestFiling: CivilDate
    let limitingFactor: LimitingFactor
    let dateWithoutPresumption: CivilDate?
    let presenceRequired, presenceAtEarliest: Int
    let warnings: [NaturalizationWarning]
}

enum NaturalizationCalculator {
    static func compute(_ p: Profile, path: NaturalizationPath, today: CivilDate) -> NaturalizationResult? {
        if path == .threeYear, p.marriedSince == nil { return nil }
        guard let before = beforePresence(p, path: path, today: today) else { return nil }
        let n = path.years
        let anniversary = p.residentSince.adding(years: n), early = anniversary.adding(days: -90)
        var earliest = before.date, factor = before.factor, withoutPresumption = before.withoutPresumption
        let trips = countedTrips(p, today: today)
        let counter = AbroadCounter(trips: trips, today: today)
        var present = daysPresent(p, counter: counter, path: path, filingOn: earliest)
        var guardDays = 0
        while present < path.presenceRequired && guardDays < 366 * 12 {
            earliest = earliest.adding(days: 1)
            present = daysPresent(p, counter: counter, path: path, filingOn: earliest)
            factor = .physicalPresence
            guardDays += 1
        }
        if let w = withoutPresumption, w <= earliest { withoutPresumption = nil }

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
        if trips.contains(where: { $0.isOngoing(today: today) }) { warnings.append(.currentlyAbroad) }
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

    static func countedTrips(_ p: Profile, today: CivilDate) -> [Trip] {
        p.trips.filter { ($0.returned ?? today) > p.residentSince }
    }

    /// Days in the US in the N years before `f`, clipped at `residentSince` (DECISIONS #7).
    static func daysPresent(_ p: Profile, counter: AbroadCounter, path: NaturalizationPath, filingOn f: CivilDate) -> Int {
        let start = Swift.max(f.adding(years: -path.years), p.residentSince), end = f.adding(days: -1)
        guard start <= end else { return 0 }
        return start.days(to: end) + 1 - counter.daysAbroad(from: start, to: end)
    }

    /// Earliest filing date before physical presence (early window, marriage/citizenship, 1-year breaks).
    static func beforePresence(_ p: Profile, path: NaturalizationPath, today: CivilDate, excluding: UUID? = nil)
        -> (date: CivilDate, factor: LimitingFactor, withoutPresumption: CivilDate?)? {
        var earliest = p.residentSince.adding(years: path.years).adding(days: -90)
        var factor = LimitingFactor.earlyFilingWindow
        if path == .threeYear {
            guard p.marriedToCitizen else { return nil }
            if let m = p.marriedSince?.adding(years: 3), m > earliest { earliest = m; factor = .marriage }
            if let s = p.spouseCitizenSince?.adding(years: 3), s > earliest { earliest = s; factor = .spouseCitizenship }
        }
        // Policy Manual Vol. 12, Part D, Ch. 3, Table 2: 90-day early filing is not applied after a 1-year break.
        var withoutPresumption: CivilDate?
        let breakYears = path.years - 1
        for t in countedTrips(p, today: today) where t.id != excluding && Absence.level(t, today: today) == .oneYearOrMore {
            let back = t.returned ?? today.adding(days: 1)
            let afterBreak = back.adding(years: breakYears).adding(days: 1)
            let safe = back.adding(years: breakYears).adding(months: 6)
            if afterBreak > earliest { earliest = afterBreak; factor = .longAbsence }
            withoutPresumption = Swift.max(withoutPresumption ?? safe, safe)
        }
        return (earliest, factor, withoutPresumption)
    }

    static func all(_ p: Profile, today: CivilDate) -> [NaturalizationResult] {
        NaturalizationPath.allCases.compactMap { compute(p, path: $0, today: today) }
            .sorted { $0.earliestFiling < $1.earliestFiling }
    }
}
