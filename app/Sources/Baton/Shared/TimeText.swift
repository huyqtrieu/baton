import Foundation

/// Short Vietnamese times. The time zone is a parameter so tests do not depend on the machine.
struct TimeText {
    private var calendar: Calendar

    init(timeZone: TimeZone = .autoupdatingCurrent) {
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
    }

    func clock(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    func reset(_ date: Date, now: Date) -> String {
        switch days(from: now, to: date) {
        case ...0: "reset lúc \(clock(date))"
        case 1: "reset \(clock(date)) ngày mai"
        case 2...6: "reset \(clock(date)) \(weekday(date))"
        default: "reset \(clock(date)) ngày \(calendar.component(.day, from: date))/\(calendar.component(.month, from: date))"
        }
    }

    func ago(_ date: Date, now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return "vừa xong" }
        if minutes < 60 { return "\(minutes) phút trước" }
        if minutes < 48 * 60 { return "\(minutes / 60) giờ trước" }
        return "\(minutes / 60 / 24) ngày trước"
    }

    func day(_ date: Date, now: Date) -> String {
        switch days(from: now, to: date) {
        case 0: return "Hôm nay"
        case -1: return "Hôm qua"
        default:
            let parts = calendar.dateComponents([.day, .month, .year], from: date)
            return "Ngày \(parts.day ?? 0)/\(parts.month ?? 0)/\(parts.year ?? 0)"
        }
    }

    private func days(from: Date, to: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    private func weekday(_ date: Date) -> String {
        ["Chủ Nhật", "thứ Hai", "thứ Ba", "thứ Tư", "thứ Năm", "thứ Sáu", "thứ Bảy"][calendar.component(.weekday, from: date) - 1]
    }
}
