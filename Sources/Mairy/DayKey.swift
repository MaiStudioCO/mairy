import Foundation

/// Days are named by their local calendar date, "yyyy-MM-dd".
enum DayKey {
    static let turkish = Locale(identifier: "tr_TR")

    static var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        c.firstWeekday = 2 // Monday
        return c
    }()

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func turkishFormatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = turkish
        f.timeZone = .current
        f.dateFormat = format
        return f
    }

    private static let dayMonthF = turkishFormatter("d MMMM")
    private static let weekdayF = turkishFormatter("EEEE")
    private static let monthYearF = turkishFormatter("MMMM yyyy")
    private static let longF = turkishFormatter("d MMMM yyyy")
    static let timeF = turkishFormatter("HH:mm")

    static func key(for date: Date) -> String { keyFormatter.string(from: date) }
    static func date(from key: String) -> Date? { keyFormatter.date(from: key) }
    static var today: String { key(for: Date()) }

    static func adding(days: Int, to key: String) -> String {
        guard let d = date(from: key), let n = calendar.date(byAdding: .day, value: days, to: d) else { return key }
        return self.key(for: n)
    }

    private static func format(_ f: DateFormatter, _ key: String) -> String {
        guard let d = date(from: key) else { return key }
        return f.string(from: d)
    }

    /// "28 Kasım"
    static func dayMonth(_ key: String) -> String { format(dayMonthF, key) }
    /// "Cumartesi"
    static func weekday(_ key: String) -> String { format(weekdayF, key) }
    /// "Kasım 2026"
    static func monthYear(_ key: String) -> String { format(monthYearF, key) }
    /// "28 Kasım 2026"
    static func longTurkish(_ key: String) -> String { format(longF, key) }
    /// "18:42"
    static func time(_ date: Date) -> String { timeF.string(from: date) }

    /// Completed years on that day; nil when the day is before the birth date.
    static func ageYears(birth: Date, on key: String) -> Int? {
        guard let day = date(from: key) else { return nil }
        let start = calendar.startOfDay(for: birth)
        guard day >= start else { return nil }
        return calendar.dateComponents([.year], from: start, to: day).year
    }
}
