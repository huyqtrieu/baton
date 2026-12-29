import BatonKit
import Foundation

enum AccountText {
    struct Life: Equatable {
        var text: String
        var level: Level
    }

    static let noQuota = "No quota yet"
    static let paying = "Every new session costs money for what it uses until you change back yourself, even after the quota resets."

    static func kind(_ account: Account) -> String {
        let tail = account.tail.isEmpty ? "" : " …\(account.tail)"
        return switch account.kind {
        case .login: "Signed in to Claude Code"
        case .token: "Long-lived token\(tail)"
        case .apiKey: "API key\(tail), pay per use"
        }
    }

    /// Also says who the main account is, because another person can sign in to Claude Code.
    static func kind(_ account: Account, in status: Status) -> String {
        guard account.kind == .login else { return kind(account) }
        if !status.mainEmail.isEmpty { return "\(kind(account)), \(status.mainEmail)" }
        return status.mainProblem.isEmpty ? kind(account) : status.mainProblem
    }

    static func life(_ account: Account) -> Life? {
        guard let days = account.daysLeft else { return nil }
        if days <= 0 { return Life(text: "Token has expired, replace it", level: .low) }
        if days <= 30 { return Life(text: "Token has \(TimeText.count(days, "day")) left, create a new one soon", level: .medium) }
        return Life(text: "Token has \(TimeText.count(days, "day")) left", level: .good)
    }

    static func spoken(_ quota: Quota?) -> String {
        guard let quota else { return noQuota }
        let five = quota.fiveHour.map { "\($0.left)% left in the 5-hour window" } ?? "No data yet for the 5-hour window"
        let seven = quota.sevenDay.map { "\($0.left)% left in the 7-day window" } ?? "no data yet for the 7-day window"
        return "\(five), \(seven)"
    }

    /// Empty when there is no number, so that only the icon shows.
    static func menuTitle(_ status: Status?, now: Date) -> String {
        guard let account = status?.activeAccount else { return "" }
        if account.kind == .apiKey || status?.fallbackAccount(at: now) != nil { return "API" }
        return account.quota?.live(at: now)?.fiveHour.map { "\($0.left)%" } ?? ""
    }

    /// An API key has no end, so its baton is full.
    static func menuBands(_ status: Status?, now: Date) -> Int {
        if menuTitle(status, now: now) == "API" { return BatonGlyph.bands }
        return BatonGlyph.filled(left: status?.activeAccount?.quota?.live(at: now)?.fiveHour?.left)
    }

    static func isBroken(_ account: Account) -> Bool { !account.error.isEmpty || (account.daysLeft ?? 1) <= 0 }

    /// The few words at the end of a row in the menu bar panel.
    static func brief(_ account: Account, quota: Quota?) -> String {
        if (account.daysLeft ?? 1) <= 0 { return "Token expired" }
        if !account.error.isEmpty { return "Problem" }
        if account.kind == .apiKey { return "Pay per use" }
        if let window = quota?.fiveHour { return "\(window.left)% of 5 hours" }
        if let window = quota?.sevenDay { return "\(window.left)% of 7 days" }
        return noQuota
    }
}

extension Account {
    /// The main login belongs to Claude Code, so Baton holds no secret for it.
    var hasSecret: Bool { kind != .login }
}

extension Status {
    var activeAccount: Account? { accounts.first { $0.id == active } }
    var backupAccount: Account? { accounts.first { $0.id == backupKey && $0.kind == .apiKey } }
    /// The API key that new sessions use right now instead of the active account.
    func fallbackAccount(at now: Date) -> Account? {
        guard let fallback, Double(fallback.until) > now.timeIntervalSince1970 else { return nil }
        return accounts.first { $0.id == fallback.to }
    }

    var newestEvents: [Event] { events.sorted { $0.atMs > $1.atMs } }

    func accountName(_ id: String) -> String { accounts.first { $0.id == id }?.name ?? "Deleted account" }

    func removalBlock(_ account: Account) -> String? {
        if !account.hasSecret { return "The main account cannot be deleted" }
        if account.id == active { return "In use, choose another account before you delete it" }
        return nil
    }
}
