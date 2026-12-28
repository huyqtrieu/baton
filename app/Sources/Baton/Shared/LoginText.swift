import BatonKit
import Foundation

/// What the app says about a plan signed in to a tool.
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
        if minutes <= 0 { return "khung hiện tại" }
        if minutes % 1440 == 0 { return "\(minutes / 1440) ngày" }
        if minutes % 60 == 0 { return "\(minutes / 60) giờ" }
        return "\(minutes) phút"
    }

    /// One line for the menu: the window with the least left.
    static func summary(_ login: Login, now: Date) -> String {
        guard let least = login.live(at: now).min(by: { $0.left < $1.left }) else {
            return "\(tool(login)): \(login.problem.isEmpty ? AccountText.noQuota.lowercased() : login.problem.lowercasedFirst)"
        }
        let group = least.group.isEmpty ? "" : "\(least.group) "
        return "\(tool(login)): \(group)còn \(least.left)% trong \(span(least.minutes))"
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
    /// Everything but the Claude account that is signed in, which is the main account.
    var otherLogins: [Login] { logins.filter { $0.tool != "claude" || !$0.current } }
    /// Who the main account is right now, or empty when unknown.
    var mainEmail: String { logins.first { $0.tool == "claude" && $0.current }?.email ?? "" }
    var mainProblem: String { logins.first { $0.tool == "claude" && $0.current }?.problem ?? "" }
}

private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
