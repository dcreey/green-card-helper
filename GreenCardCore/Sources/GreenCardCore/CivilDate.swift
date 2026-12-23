import Foundation

/// A calendar date with no time of day and no time zone (a "civil" date), like the dates printed on a green card.
///
/// All arithmetic uses the Gregorian calendar fixed to UTC, so daylight-saving changes and the phone's time zone
/// can never move a deadline by a day. Convert to and from `Date` only at the edges (date pickers, notifications).
struct CivilDate: Codable, Hashable, Comparable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    /// Creates a date, normalizing out-of-range values (for example February 30 becomes March 2).
    init(_ year: Int, _ month: Int, _ day: Int) {
        let comps = DateComponents(year: year, month: month, day: day)
        let date = CivilDate.calendar.date(from: comps)!
        let norm = CivilDate.calendar.dateComponents([.year, .month, .day], from: date)
        self.year = norm.year!
        self.month = norm.month!
        self.day = norm.day!
    }

    /// The civil date that `date` falls on in `timeZone` (the phone's own zone by default: "today" is the user's today).
    init(_ date: Date, in timeZone: TimeZone = .current) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        self.init(comps.year!, comps.month!, comps.day!)
    }

    static func today(in timeZone: TimeZone = .current) -> CivilDate { CivilDate(Date(), in: timeZone) }

    /// Midnight UTC of this date. Use only for arithmetic; for display use `localDate`.
    var utcDate: Date { CivilDate.calendar.date(from: DateComponents(year: year, month: month, day: day))! }

    /// Noon on this date in the phone's time zone: safe to hand to a DatePicker or a formatter.
    var localDate: Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    var isLeapYear: Bool { CivilDate.isLeap(year) }
    static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }

    func adding(days: Int) -> CivilDate {
        CivilDate(CivilDate.calendar.date(byAdding: .day, value: days, to: utcDate)!, in: CivilDate.calendar.timeZone)
    }

    /// Adds calendar months. A day that doesn't exist in the target month is clamped to its last day
    /// (August 31 minus 6 months is February 28 or 29), which is how Foundation and most people count months.
    func adding(months: Int) -> CivilDate {
        CivilDate(CivilDate.calendar.date(byAdding: .month, value: months, to: utcDate)!, in: CivilDate.calendar.timeZone)
    }

    /// Adds whole years: the anniversary. February 29 in a year that has no February 29 becomes **March 1**
    /// (the later of the two possible days), so a filing date computed from it is never a day too early.
    /// See DECISIONS.md; a lawyer must confirm this convention.
    func adding(years: Int) -> CivilDate {
        let y = year + years
        if month == 2 && day == 29 && !CivilDate.isLeap(y) { return CivilDate(y, 3, 1) }
        return CivilDate(y, month, day)
    }

    /// Whole days from `self` to `other` (positive when `other` is later).
    func days(to other: CivilDate) -> Int {
        CivilDate.calendar.dateComponents([.day], from: utcDate, to: other.utcDate).day!
    }

    static func < (a: CivilDate, b: CivilDate) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// Parses "YYYY-MM-DD" (used by rules.json and tests).
    init?(iso: String) {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(parts[0], parts[1], parts[2])
    }

    /// The date formatted for the user's language, long style ("March 12, 2030" / "12 de marzo de 2030").
    var formatted: String { localDate.formatted(date: .long, time: .omitted) }
}
