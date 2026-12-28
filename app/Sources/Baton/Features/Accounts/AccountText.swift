import BatonKit
import Foundation

/// What the app says about an account.
enum AccountText {
    struct Life: Equatable {
        var text: String
        var level: Level
    }

    static let noQuota = "Chưa có số liệu"
    /// Shown before an API key becomes the active account.
    static let paying = "Mọi phiên mới sẽ tính tiền theo lượng dùng cho đến khi bạn tự đổi lại, kể cả sau khi quota đã reset."

    static func kind(_ account: Account) -> String {
        let tail = account.tail.isEmpty ? "" : " …\(account.tail)"
        return switch account.kind {
        case .login: "Đăng nhập trong Claude Code"
        case .token: "Token dài hạn\(tail)"
        case .apiKey: "API key\(tail), trả tiền theo lượng dùng"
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
        if days <= 0 { return Life(text: "Token đã hết hạn, hãy thay token", level: .low) }
        if days <= 30 { return Life(text: "Token còn \(days) ngày, nên tạo lại", level: .medium) }
        return Life(text: "Token còn \(days) ngày", level: .good)
    }

    static func spoken(_ quota: Quota?) -> String {
        guard let quota else { return noQuota }
        let five = quota.fiveHour.map { "Còn \($0.left)% trong 5 giờ" } ?? "5 giờ chưa có số liệu"
        let seven = quota.sevenDay.map { "còn \($0.left)% trong 7 ngày" } ?? "7 ngày chưa có số liệu"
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
        if (account.daysLeft ?? 1) <= 0 { return "Token hết hạn" }
        if !account.error.isEmpty { return "Có lỗi" }
        if account.kind == .apiKey { return "Trả tiền" }
        if let window = quota?.fiveHour { return "\(window.left)% trong 5 giờ" }
        if let window = quota?.sevenDay { return "\(window.left)% trong 7 ngày" }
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

    func accountName(_ id: String) -> String { accounts.first { $0.id == id }?.name ?? "Account đã xóa" }

    /// Why an account can not be removed, or nil when it can.
    func removalBlock(_ account: Account) -> String? {
        if !account.hasSecret { return "Không xóa được account chính" }
        if account.id == active { return "Đang dùng, hãy chọn account khác trước khi xóa" }
        return nil
    }
}
