import Foundation

/// Time-zone-free calendar date; all arithmetic runs in UTC Gregorian so DST/TZ never shifts a deadline.
struct CivilDate: Codable, Hashable, Comparable, CustomStringConvertible {
    let year, month, day: Int

    static let calendar = gregorian(in: TimeZone(identifier: "UTC")!)

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }

    init(_ year: Int, _ month: Int, _ day: Int) {
        let date = CivilDate.calendar.date(from: DateComponents(year: year, month: month, day: day))!
        let norm = CivilDate.calendar.dateComponents([.year, .month, .day], from: date)
        self.year = norm.year!; self.month = norm.month!; self.day = norm.day!
    }

    init(_ date: Date, in timeZone: TimeZone = .current) {
        let c = CivilDate.gregorian(in: timeZone).dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    static func today(in timeZone: TimeZone = .current) -> CivilDate { CivilDate(Date(), in: timeZone) }

    var utcDate: Date { CivilDate.calendar.date(from: DateComponents(year: year, month: month, day: day))! }

    /// Noon local time: safe for DatePicker and formatters.
    var localDate: Date {
        CivilDate.gregorian(in: .current).date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }

    private func adding(_ unit: Calendar.Component, _ value: Int) -> CivilDate {
        CivilDate(CivilDate.calendar.date(byAdding: unit, value: value, to: utcDate)!, in: CivilDate.calendar.timeZone)
    }

    func adding(days: Int) -> CivilDate { adding(.day, days) }
    func adding(months: Int) -> CivilDate { adding(.month, months) }

    /// Feb 29 in a non-leap year becomes March 1 so filing dates are never a day early (see DECISIONS.md).
    func adding(years: Int) -> CivilDate {
        let y = year + years
        return month == 2 && day == 29 && !CivilDate.isLeap(y) ? CivilDate(y, 3, 1) : CivilDate(y, month, day)
    }

    func days(to other: CivilDate) -> Int {
        CivilDate.calendar.dateComponents([.day], from: utcDate, to: other.utcDate).day!
    }

    static func < (a: CivilDate, b: CivilDate) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }

    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    init?(iso: String) {
        let parts = iso.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        let candidate = CivilDate(y, m, d)
        guard (candidate.year, candidate.month, candidate.day) == (y, m, d) else { return nil }
        self = candidate
    }

    var formatted: String { localDate.formatted(date: .long, time: .omitted) }
}
