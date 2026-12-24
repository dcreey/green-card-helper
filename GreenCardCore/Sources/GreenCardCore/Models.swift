import Foundation

/// Which green card the person holds. Decides which renewal rule applies.
enum CardType: String, Codable, CaseIterable, Identifiable {
    /// 10-year Permanent Resident Card: renew with Form I-90.
    case tenYear
    /// 2-year conditional card from marriage: remove conditions with Form I-751.
    case conditionalMarriage
    /// 2-year conditional card from investment (EB-5): remove conditions with Form I-829.
    case conditionalInvestor

    var id: String { rawValue }
    var isConditional: Bool { self != .tenYear }
    /// The form that removes conditions, for conditional cards.
    var removalForm: String? {
        switch self {
        case .tenYear: return nil
        case .conditionalMarriage: return "I-751"
        case .conditionalInvestor: return "I-829"
        }
    }
}

/// One trip outside the United States. `returned == nil` means the person is still abroad.
struct Trip: Codable, Hashable, Identifiable {
    var id = UUID()
    var departed: CivilDate
    var returned: CivilDate?
    var note: String = ""
    /// True when the app found this trip from the phone's location (the dates are a best guess for the person to check);
    /// nil for trips typed in. Optional so profiles saved before this field existed still load (MigrationTests).
    var detected: Bool? = nil

    /// Days spent outside the US. USCIS counts the day you leave and the day you come back as days *in* the US
    /// (Policy Manual, Vol. 12, Part D, Ch. 4), so a trip that leaves on the 1st and returns on the 3rd is 1 day abroad.
    /// For a trip still going on, days abroad up to and including `today`.
    func daysAbroad(today: CivilDate) -> Int {
        if let r = returned { return Swift.max(0, departed.days(to: r) - 1) }
        return Swift.max(0, departed.days(to: today))
    }

    /// The first and last day actually spent abroad, or nil when there are none (a same-day or next-day return).
    func abroadRange(today: CivilDate) -> ClosedRange<CivilDate>? {
        let first = departed.adding(days: 1)
        let last = returned.map { $0.adding(days: -1) } ?? today
        return first <= last ? first...last : nil
    }

    func isPlanned(today: CivilDate) -> Bool { departed > today }
}

/// Everything the app knows about the person. Stays on the phone.
struct Profile: Codable, Hashable {
    var cardType: CardType = .tenYear
    /// "Resident since" date printed on the card (the date permanent residence began; for conditional residents, the date
    /// conditional residence began, which also starts the naturalization clock).
    var residentSince: CivilDate
    /// "Card expires" date printed on the card.
    var cardExpires: CivilDate
    var birthDate: CivilDate?
    /// Whether Selective Service registration rules apply (men, by sex assigned at birth, who live in the US between 18 and 26).
    var selectiveServiceApplies: Bool = false
    var selectiveServiceRegistered: Bool = false
    /// The date the person came to live in the US, if different from `residentSince` (used for the Selective Service deadline).
    var arrivedInUS: CivilDate?
    /// Married to, and living with, a US citizen.
    var marriedToCitizen: Bool = false
    var marriedSince: CivilDate?
    /// When the spouse became a citizen; nil means the spouse was a citizen at the marriage (or by birth).
    var spouseCitizenSince: CivilDate?
    /// When the person started living in their current state (naturalization needs 3 months there).
    var livingInStateSince: CivilDate?
    /// Last move, and whether the address change (AR-11) has been reported.
    var lastMove: CivilDate?
    var lastMoveReported: Bool = false
    /// When the removal-of-conditions petition (I-751/I-829) or renewal (I-90) was filed, if it was.
    var removalPetitionFiled: CivilDate?
    var renewalFiled: CivilDate?
    var trips: [Trip] = []
}
