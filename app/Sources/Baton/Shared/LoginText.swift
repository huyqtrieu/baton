import BatonKit
import Foundation

enum LoginText {
    static func tool(_ login: Login) -> String {
        switch login.tool {
        case "claude": "Claude"
        case "antigravity": "Antigravity"
        case "codex": "Codex"
        default: login.tool
        }
    }

    static func span(_ minutes: Int) -> String {
        if minutes <= 0 { return "the current window" }
        if minutes % 1440 == 0 { return TimeText.count(minutes / 1440, "day") }
        if minutes % 60 == 0 { return TimeText.count(minutes / 60, "hour") }
        return TimeText.count(minutes, "minute")
    }

    /// The same as a name: "5-hour window".
    static func window(_ minutes: Int) -> String {
        if minutes <= 0 { return "current window" }
        if minutes % 1440 == 0 { return "\(minutes / 1440)-day window" }
        if minutes % 60 == 0 { return "\(minutes / 60)-hour window" }
        return "\(minutes)-minute window"
    }
}

extension Login {
    var updated: Date { Date(timeIntervalSince1970: TimeInterval(updatedMs) / 1000) }

    /// Drops windows that reset after the status was read.
    func live(at now: Date) -> [Limit] {
        limits.filter { $0.resetsAt == 0 || Double($0.resetsAt) > now.timeIntervalSince1970 }
    }

    /// The groups in the order the tool gave them, each with its shortest window first.
    func groups(at now: Date) -> [(name: String, limits: [Limit])] {
        var groups: [(name: String, limits: [Limit])] = []
        for limit in live(at: now) {
            if let index = groups.firstIndex(where: { $0.name == limit.group }) {
                groups[index].limits.append(limit)
            } else {
                groups.append((limit.group, [limit]))
            }
        }
        return groups.map { ($0.name, $0.limits.sorted { $0.minutes < $1.minutes }) }
    }
}

extension Status {
    /// Everything but the Claude account that is signed in, which is the main account. A tool nobody is
    /// signed in to, or one that uses an API key, has no account to show and is left out.
    var otherLogins: [Login] { logins.filter { !$0.email.isEmpty && ($0.tool != "claude" || !$0.current) } }
    /// Who the main account is right now, or empty when unknown.
    var mainEmail: String { logins.first { $0.tool == "claude" && $0.current }?.email ?? "" }
    /// The main account goes by its email, unless the user named it.
    func shownName(_ account: Account) -> String {
        account.kind == .login && account.name == Account.mainName && !mainEmail.isEmpty ? mainEmail : account.name
    }
    var mainProblem: String { logins.first { $0.tool == "claude" && $0.current }?.problem ?? "" }
}
