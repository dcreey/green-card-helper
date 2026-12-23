import Foundation

/// One dated thing the person has to do, or should know about. `ruleID` points into rules.json.
struct Deadline: Hashable, Identifiable {
    enum Kind: String, Hashable {
        case addressChange        // AR-11 within 10 days of moving
        case cardRenewal          // I-90, from 6 months before expiry
        case removeConditions     // I-751 / I-829, the 90 days before expiry
        case age14Replacement     // new card after the 14th birthday
        case selectiveService     // register within 30 days
        case naturalization       // earliest N-400 date
        case reentryPermit        // before a long planned trip
        case tripReturn180        // ongoing trip: come back by this day to stay at 180 days or fewer
        case tripReturnOneYear    // ongoing trip: come back by this day to stay under a year
    }

    var kind: Kind
    /// When the window opens (or the single date, if there is no window).
    var opens: CivilDate
    /// The last day, if there is one.
    var due: CivilDate?
    var ruleID: String
    var id: String { "\(kind.rawValue)-\(opens)" }

    /// The date to sort by and show first: the due date once the window is open, otherwise the opening date.
    func keyDate(today: CivilDate) -> CivilDate {
        if let d = due, opens <= today { return d }
        return opens
    }
}

enum DeadlineCalculator {
    /// AR-11: report a new address within 10 days of moving (8 U.S.C. 1305(a)). Day 10 after the move is the last day.
    static func addressChangeDue(moved: CivilDate) -> CivilDate { moved.adding(days: 10) }

    /// I-90 renewal opens when the card "will be expiring within six months" (8 CFR 264.5(b)(2)): the first day from which
    /// six calendar months later reaches the expiry date. (August 31 expiry → opens March 1, not February 28.)
    static func renewalWindowOpens(expires: CivilDate) -> CivilDate {
        var d = expires.adding(months: -6)
        while d.adding(months: 6) < expires { d = d.adding(days: 1) }
        // Step back while the previous day also qualifies (covers month-end clamping in the other direction).
        while d.adding(days: -1).adding(months: 6) >= expires { d = d.adding(days: -1) }
        return d
    }

    /// I-751/I-829: "within the 90-day period immediately preceding the second anniversary" (8 CFR 216.4(a)(1)).
    /// The second anniversary is the card's expiry date, so the window is expiry − 90 days through the day before expiry.
    static func removalWindow(expires: CivilDate) -> ClosedRange<CivilDate> { expires.adding(days: -90)...expires.adding(days: -1) }

    /// With a filed I-751 receipt, status is extended 48 months past the card's expiry (USCIS, "Removing Conditions…").
    static func i751ExtendedTo(expires: CivilDate) -> CivilDate { expires.adding(months: 48) }
    /// With a filed I-90 receipt, the expired card plus receipt show status for 36 months past expiry (USCIS, "Replace Your Green Card").
    static func i90ExtendedTo(expires: CivilDate) -> CivilDate { expires.adding(months: 36) }

    /// Selective Service: within 30 days of the 18th birthday, or of arriving if aged 18–25 (sss.gov). Nil when the rule
    /// doesn't apply (arrived at 26 or older).
    static func selectiveServiceDue(birth: CivilDate, arrived: CivilDate) -> CivilDate? {
        let eighteen = birth.adding(years: 18), twentySix = birth.adding(years: 26)
        let start = Swift.max(eighteen, arrived)
        guard start < twentySix else { return nil }
        return Swift.min(start.adding(days: 30), twentySix.adding(days: -1))
    }

    /// What failing to register means for naturalization, by age (Policy Manual Vol. 12, Part D, Ch. 7).
    enum SelectiveServiceAge: Equatable { case under26, from26to31, over31 }
    static func selectiveServiceAgeBand(birth: CivilDate, on date: CivilDate) -> SelectiveServiceAge {
        if date < birth.adding(years: 26) { return .under26 }
        if date <= birth.adding(years: 31) { return .from26to31 }
        return .over31
    }

    /// Age 14: a new card is required at 14 unless the card expires before the 16th birthday (8 CFR 264.5(b)(8)).
    static func age14Replacement(birth: CivilDate, expires: CivilDate) -> CivilDate? {
        let fourteen = birth.adding(years: 14)
        return expires < birth.adding(years: 16) ? nil : fourteen
    }

    static func all(_ p: Profile, today: CivilDate) -> [Deadline] {
        var out: [Deadline] = []
        if let m = p.lastMove, !p.lastMoveReported {
            out.append(Deadline(kind: .addressChange, opens: m, due: addressChangeDue(moved: m), ruleID: "address-change"))
        }
        if p.cardType.isConditional {
            if p.removalPetitionFiled == nil {
                let w = removalWindow(expires: p.cardExpires)
                let rule = p.cardType == .conditionalMarriage ? "remove-conditions-marriage" : "remove-conditions-investor"
                out.append(Deadline(kind: .removeConditions, opens: w.lowerBound, due: w.upperBound, ruleID: rule))
            }
        } else if p.renewalFiled == nil {
            out.append(Deadline(kind: .cardRenewal, opens: renewalWindowOpens(expires: p.cardExpires), due: p.cardExpires.adding(days: -1),
                                ruleID: "card-renewal"))
        }
        if let b = p.birthDate {
            if let d = age14Replacement(birth: b, expires: p.cardExpires), d >= today.adding(days: -365), d >= p.residentSince {
                out.append(Deadline(kind: .age14Replacement, opens: d, due: nil, ruleID: "age-14"))
            }
            if p.selectiveServiceApplies, !p.selectiveServiceRegistered,
               let due = selectiveServiceDue(birth: b, arrived: p.arrivedInUS ?? p.residentSince), today < b.adding(years: 26) {
                out.append(Deadline(kind: .selectiveService, opens: Swift.max(b.adding(years: 18), p.arrivedInUS ?? p.residentSince),
                                    due: due, ruleID: "selective-service"))
            }
        }
        if let nat = NaturalizationCalculator.all(p, today: today).first {
            out.append(Deadline(kind: .naturalization, opens: nat.earliestFiling, due: nil,
                                ruleID: nat.path == .fiveYear ? "naturalization-5-year" : "naturalization-3-year"))
        }
        for t in p.trips {
            if t.returned == nil && t.departed <= today {
                out.append(Deadline(kind: .tripReturn180, opens: Absence.returnBy180(departed: t.departed), due: nil, ruleID: "travel-180-days"))
                out.append(Deadline(kind: .tripReturnOneYear, opens: Absence.returnByOneYear(departed: t.departed), due: nil, ruleID: "travel-one-year"))
            } else if t.isPlanned(today: today), Absence.level(daysAbroad: t.daysAbroad(today: today)) >= .overSixMonths {
                out.append(Deadline(kind: .reentryPermit, opens: t.departed.adding(days: -90), due: t.departed.adding(days: -1), ruleID: "reentry-permit"))
            }
        }
        return out.sorted { $0.keyDate(today: today) < $1.keyDate(today: today) }
    }
}
