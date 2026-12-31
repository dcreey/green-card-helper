import Foundation

struct Deadline: Hashable, Identifiable {
    enum Kind: String, Hashable {
        case addressChange, cardRenewal, removeConditions, age14Replacement, selectiveService
        case naturalization, reentryPermit, tripReturn180, tripReturnOneYear
    }

    var kind: Kind
    var opens: CivilDate
    var due: CivilDate?
    var ruleID: String
    var id: String { "\(kind.rawValue)-\(opens)" }

    func keyDate(today: CivilDate) -> CivilDate { (opens <= today ? due : nil) ?? opens }
}

enum DeadlineCalculator {
    static func addressChangeDue(moved: CivilDate) -> CivilDate { moved.adding(days: 10) }

    /// First day from which +6 calendar months reaches expiry (8 CFR 264.5(b)(2)); handles month-end clamping both ways.
    static func renewalWindowOpens(expires: CivilDate) -> CivilDate {
        var d = expires.adding(months: -6)
        while d.adding(months: 6) < expires { d = d.adding(days: 1) }
        while d.adding(days: -1).adding(months: 6) >= expires { d = d.adding(days: -1) }
        return d
    }

    static func removalWindow(expires: CivilDate) -> ClosedRange<CivilDate> { expires.adding(days: -90)...expires.adding(days: -1) }
    static func i751ExtendedTo(expires: CivilDate) -> CivilDate { expires.adding(months: 48) }
    static func i90ExtendedTo(expires: CivilDate) -> CivilDate { expires.adding(months: 36) }

    static func selectiveServiceDue(birth: CivilDate, arrived: CivilDate) -> CivilDate? {
        let start = Swift.max(birth.adding(years: 18), arrived), twentySix = birth.adding(years: 26)
        return start < twentySix ? Swift.min(start.adding(days: 30), twentySix.adding(days: -1)) : nil
    }

    enum SelectiveServiceAge: Equatable { case under26, from26to31, over31 }
    static func selectiveServiceAgeBand(birth: CivilDate, on date: CivilDate) -> SelectiveServiceAge {
        date < birth.adding(years: 26) ? .under26 : date <= birth.adding(years: 31) ? .from26to31 : .over31
    }

    /// Required at 14 unless the card expires before the 16th birthday (8 CFR 264.5(b)(8)).
    static func age14Replacement(birth: CivilDate, expires: CivilDate) -> CivilDate? {
        expires < birth.adding(years: 16) ? nil : birth.adding(years: 14)
    }

    static func all(_ p: Profile, today: CivilDate) -> [Deadline] {
        var out: [Deadline] = []
        func add(_ kind: Deadline.Kind, _ opens: CivilDate, due: CivilDate? = nil, rule: String) {
            out.append(Deadline(kind: kind, opens: opens, due: due, ruleID: rule))
        }
        if let m = p.lastMove, !p.lastMoveReported {
            add(.addressChange, m, due: addressChangeDue(moved: m), rule: "address-change")
        }
        if p.cardType.isConditional {
            if p.removalPetitionFiled == nil {
                let w = removalWindow(expires: p.cardExpires)
                add(.removeConditions, w.lowerBound, due: w.upperBound,
                    rule: p.cardType == .conditionalMarriage ? "remove-conditions-marriage" : "remove-conditions-investor")
            }
        } else if p.renewalFiled == nil {
            add(.cardRenewal, renewalWindowOpens(expires: p.cardExpires), due: p.cardExpires.adding(days: -1), rule: "card-renewal")
        }
        if let b = p.birthDate {
            if let d = age14Replacement(birth: b, expires: p.cardExpires), d >= today.adding(days: -365), d >= p.residentSince {
                add(.age14Replacement, d, rule: "age-14")
            }
            let arrived = p.arrivedInUS ?? p.residentSince
            if p.selectiveServiceApplies, !p.selectiveServiceRegistered,
               let due = selectiveServiceDue(birth: b, arrived: arrived), today < b.adding(years: 26) {
                add(.selectiveService, Swift.max(b.adding(years: 18), arrived), due: due, rule: "selective-service")
            }
        }
        if let nat = NaturalizationCalculator.all(p, today: today).first {
            add(.naturalization, nat.earliestFiling, rule: nat.path == .fiveYear ? "naturalization-5-year" : "naturalization-3-year")
        }
        for t in p.trips {
            if t.isOngoing(today: today) {
                add(.tripReturn180, Absence.returnBy180(departed: t.departed), rule: "travel-180-days")
                add(.tripReturnOneYear, Absence.returnByOneYear(departed: t.departed), rule: "travel-one-year")
            } else if t.isPlanned(today: today), Absence.level(t, today: today) >= .overSixMonths {
                add(.reentryPermit, t.departed.adding(days: -90), due: t.departed.adding(days: -1), rule: "reentry-permit")
            }
        }
        return out.sorted { $0.keyDate(today: today) < $1.keyDate(today: today) }
    }
}
