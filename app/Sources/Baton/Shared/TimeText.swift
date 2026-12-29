import Foundation

/// Short English times. The time zone is a parameter so tests do not depend on the machine.
struct TimeText {
    private var calendar: Calendar

    init(timeZone: TimeZone = .autoupdatingCurrent) {
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
    }

    /// "1 minute", "2 minutes".
    static func count(_ number: Int, _ unit: String) -> String { number == 1 ? "1 \(unit)" : "\(number) \(unit)s" }

    func clock(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    func reset(_ date: Date, now: Date) -> String {
        switch days(from: now, to: date) {
        case ...0: "resets at \(clock(date))"
        case 1: "resets tomorrow at \(clock(date))"
        case 2...6: "resets \(weekday(date)) at \(clock(date))"
        default: "resets \(monthDay(date)) at \(clock(date))"
        }
    }

    func ago(_ date: Date, now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return "just now" }
        if minutes < 60 { return "\(Self.count(minutes, "minute")) ago" }
        if minutes < 48 * 60 { return "\(Self.count(minutes / 60, "hour")) ago" }
        return "\(Self.count(minutes / 60 / 24, "day")) ago"
    }

    func day(_ date: Date, now: Date) -> String {
        switch days(from: now, to: date) {
        case 0: return "Today"
        case -1: return "Yesterday"
        default:
            return "\(monthDay(date)), \(calendar.component(.year, from: date))"
        }
    }

    private func days(from: Date, to: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    private func monthDay(_ date: Date) -> String {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(months[calendar.component(.month, from: date) - 1]) \(calendar.component(.day, from: date))"
    }

    private func weekday(_ date: Date) -> String {
        ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][calendar.component(.weekday, from: date) - 1]
    }
}
