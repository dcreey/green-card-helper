import Foundation

enum CardType: String, Codable, CaseIterable, Identifiable {
    case tenYear, conditionalMarriage, conditionalInvestor

    var id: String { rawValue }
    var isConditional: Bool { self != .tenYear }
    var removalForm: String? {
        switch self {
        case .tenYear: return nil
        case .conditionalMarriage: return "I-751"
        case .conditionalInvestor: return "I-829"
        }
    }
}

struct Trip: Codable, Hashable, Identifiable {
    var id = UUID()
    var departed: CivilDate
    var returned: CivilDate?
    var note: String = ""
    /// Optional so older profiles without this field still decode (MigrationTests).
    var detected: Bool? = nil

    /// USCIS counts departure and return days as days in the US (Policy Manual Vol. 12, Part D, Ch. 4).
    func daysAbroad(today: CivilDate) -> Int {
        if let r = returned { return Swift.max(0, departed.days(to: r) - 1) }
        return Swift.max(0, departed.days(to: today))
    }

    func abroadRange(today: CivilDate) -> ClosedRange<CivilDate>? {
        let first = departed.adding(days: 1)
        let last = returned.map { $0.adding(days: -1) } ?? today
        return first <= last ? first...last : nil
    }

    func isPlanned(today: CivilDate) -> Bool { departed > today }
    func isOngoing(today: CivilDate) -> Bool { returned == nil && departed <= today }
}

struct Profile: Codable, Hashable {
    var cardType: CardType = .tenYear
    var residentSince: CivilDate
    var cardExpires: CivilDate
    var birthDate: CivilDate?
    var selectiveServiceApplies: Bool = false
    var selectiveServiceRegistered: Bool = false
    var arrivedInUS: CivilDate?
    var marriedToCitizen: Bool = false
    var marriedSince: CivilDate?
    var spouseCitizenSince: CivilDate?
    var livingInStateSince: CivilDate?
    var lastMove: CivilDate?
    var lastMoveReported: Bool = false
    var removalPetitionFiled: CivilDate?
    var renewalFiled: CivilDate?
    var trips: [Trip] = []
}
