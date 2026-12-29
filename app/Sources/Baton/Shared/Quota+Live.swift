import BatonKit
import Foundation

/// SwiftUI has a `Window` too.
typealias QuotaWindow = BatonKit.Window

extension Window {
    var resetDate: Date { Date(timeIntervalSince1970: TimeInterval(resetsAt)) }
}

extension Quota {
    var updated: Date { Date(timeIntervalSince1970: TimeInterval(updatedMs) / 1000) }

    /// Drops windows that reset after the status was read; nil when none is left.
    func live(at now: Date) -> Quota? {
        let five = fiveHour.flatMap { $0.resetDate > now ? $0 : nil }
        let seven = sevenDay.flatMap { $0.resetDate > now ? $0 : nil }
        if five == nil && seven == nil { return nil }
        return Quota(fiveHour: five, sevenDay: seven, updatedMs: updatedMs)
    }

    func lowWindows(warning: Int) -> [(name: String, window: Window)] {
        [("5-hour window", fiveHour), ("7-day window", sevenDay)].compactMap { name, window in
            guard let window, Level(left: window.left, warning: warning) == .low else { return nil }
            return (name, window)
        }
    }
}
