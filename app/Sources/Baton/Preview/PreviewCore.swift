import BatonKit
import Foundation

/// Made-up accounts in memory, for BATON_PREVIEW=1. It never touches the disk or the Keychain.
actor PreviewCore: Core {
    private var state: Status
    private let delay: Duration
    private nonisolated let feed = AsyncStream<Void>.makeStream()

    init(delay: Duration = .milliseconds(400), now: Date = Date()) {
        self.delay = delay
        state = Self.sample(now: now)
        feed.continuation.yield()
    }

    nonisolated func changes() -> AsyncStream<Void> { feed.stream }

    func status() async throws -> Status { state }

    func use(_ id: String) async throws {
        try await change { state in
            let from = state.active
            state.active = id
            state.events.append(Event(atMs: Self.ms(Date()), kind: "use", from: from, to: id, cause: "user"))
        }
    }

    func add(name: String, kind: AccountKind, secret: String, created: Date?) async throws {
        let tail = String(secret.suffix(3))
        try await change { state in
            if state.accounts.contains(where: { $0.name == name }) { throw CoreError("Tên này đã có") }
            let id = "p\(state.accounts.count)-\(Self.ms(Date()))"
            let age = created.map { Int(Date().timeIntervalSince($0) / 86_400) } ?? 0
            state.accounts.append(Account(id: id, name: name, kind: kind, tail: tail, daysLeft: kind == .token ? 365 - age : nil))
            if kind == .apiKey && state.backupKey.isEmpty { state.backupKey = id }
        }
    }

    func replaceSecret(of id: String, with secret: String) async throws {
        let tail = String(secret.suffix(3))
        try await change { state in
            let index = try Self.index(id, in: state)
            if state.accounts[index].kind == .login { throw CoreError("Không làm được với account chính") }
            state.accounts[index].tail = tail
            state.accounts[index].error = ""
            if state.accounts[index].kind == .token { state.accounts[index].daysLeft = 365 }
        }
    }

    func rename(_ id: String, to name: String) async throws {
        try await change { state in
            if state.accounts.contains(where: { $0.name == name && $0.id != id }) { throw CoreError("Tên này đã có") }
            state.accounts[try Self.index(id, in: state)].name = name
        }
    }

    func remove(_ id: String) async throws {
        try await change { state in
            let index = try Self.index(id, in: state)
            if state.accounts[index].kind == .login { throw CoreError("Không làm được với account chính") }
            if state.active == id { throw CoreError("Account đang dùng. Hãy chọn account khác trước") }
            state.accounts.remove(at: index)
            if state.backupKey == id {
                state.backupKey = state.accounts.first { $0.kind == .apiKey }?.id ?? ""
                state.autoSwitch = false
            }
        }
    }

    func test(_ id: String) async throws {
        try await change { state in
            let index = try Self.index(id, in: state)
            state.accounts[index].proven = true
            state.accounts[index].error = ""
        }
    }

    func setWarning(left: Int) async throws {
        try await change { state in
            state.thresholdLeft = left
            state.autoLeft = min(state.autoLeft, left)
        }
    }

    func refreshQuota(now: Bool) async throws { try await change { _ in } }
    func forget(_ login: Login) async throws { try await change { $0.logins.removeAll { $0.id == login.id } } }
    func setRefresh(minutes: Int) async throws { try await change { $0.refreshMin = minutes } }
    func stopFallback() async throws { try await change { $0.fallback = nil } }

    func acceptClaude(_ version: String) async throws { try await change { $0.pausedClaude = nil } }

    func setShell(on: Bool) async throws { try await change { state in
        state.shell = on ? "on" : "off"
        state.claudeCommand = "/Users/me/.local/share/baton/bin/claude"
    } }
    func syncShell() async throws {}
    func githubAccounts() async throws -> [String] { ["github.com/minh-dev", "acme.ghe.com/minh"] }

    func changeMcp(_ change: McpChange) async throws {
        if case .signIn = change { try await Task.sleep(for: delay * 8) }
        try await self.change { try $0.mcp.apply(change) }
    }

    func setAuto(on: Bool, left: Int?) async throws {
        try await change { state in
            state.autoSwitch = on
            if let left { state.autoLeft = left }
        }
    }

    private func change(_ body: (inout Status) throws -> Void) async throws {
        try await Task.sleep(for: delay)
        try body(&state)
        feed.continuation.yield()
    }

    private static func index(_ id: String, in state: Status) throws -> Int {
        guard let index = state.accounts.firstIndex(where: { $0.id == id }) else { throw CoreError("Không có account này") }
        return index
    }

    private static func ms(_ date: Date) -> Int64 { Int64(date.timeIntervalSince1970 * 1000) }

    private static func sample(now: Date) -> Status {
        func window(_ left: Int, hours: Double) -> Window { Window(left: left, resetsAt: Int64(now.timeIntervalSince1970 + hours * 3600)) }
        func ago(_ minutes: Double) -> Int64 { ms(now.addingTimeInterval(-minutes * 60)) }
        return Status(
            active: "main", backupKey: "key",
            accounts: [
                Account(id: "main", name: "Account chính", kind: .login, proven: true,
                        quota: Quota(fiveHour: window(8, hours: 1.6), sevenDay: window(59, hours: 70), updatedMs: ago(2))),
                Account(id: "g1", name: "Gmail phụ 1", kind: .token, tail: "7Qx", proven: true, daysLeft: 274,
                        quota: Quota(fiveHour: window(65, hours: 3), sevenDay: window(80, hours: 120), updatedMs: ago(48))),
                Account(id: "g2", name: "Gmail phụ 2", kind: .token, tail: "m4T", proven: true, daysLeft: 12,
                        quota: Quota(fiveHour: nil, sevenDay: window(36, hours: 90), updatedMs: ago(1500))),
                Account(id: "old", name: "Gmail cũ", kind: .token, tail: "x12", error: "đăng nhập bị từ chối", daysLeft: -3),
                Account(id: "key", name: "API key", kind: .apiKey, tail: "9fK"),
            ],
            sessions: [
                Session(id: "s1", cwd: "/Users/me/work/shop-web", account: "main", busy: true, idleSinceMs: 0),
                Session(id: "s2", cwd: "/Users/me/work/client-api", account: "main", busy: false, idleSinceMs: ago(4)),
                Session(id: "s3", cwd: "/Users/me/work/blog", account: "g1", busy: false, idleSinceMs: ago(95)),
            ],
            logins: [
                Login(tool: "claude", email: "chinh@example.com", current: true),
                Login(tool: "antigravity", email: "minh@example.com", current: true, limits: [
                    Limit(group: "Gemini", minutes: 300, left: 72, resetsAt: Int64(now.timeIntervalSince1970) + 9000),
                    Limit(group: "Gemini", minutes: 10_080, left: 38, resetsAt: Int64(now.timeIntervalSince1970) + 260_000),
                    Limit(group: "Claude/GPT", minutes: 300, left: 100, resetsAt: 0),
                    Limit(group: "Claude/GPT", minutes: 10_080, left: 6, resetsAt: Int64(now.timeIntervalSince1970) + 260_000),
                ], updatedMs: ago(2)),
                Login(tool: "antigravity", email: "cu@example.com", current: false, limits: [
                    Limit(group: "Gemini", minutes: 10_080, left: 40, resetsAt: Int64(now.timeIntervalSince1970) + 90_000),
                ], updatedMs: ago(1500)),
                Login(tool: "codex", email: "", current: true, problem: "Đang dùng API key, không có quota"),
            ],
            mcp: Mcp(
                profiles: [
                    .init(id: "ca", name: "Client A", servers: [
                        .init(name: "jira-client-a", service: "jira", url: "https://mcp.atlassian.com/v2/mcp", state: "ok"),
                        .init(name: "github-client-a", service: "github", url: "https://api.githubcopilot.com/mcp", account: "github.com/minh-dev", state: "ok"),
                    ]),
                    .init(id: "cb", name: "Client B", servers: [
                        .init(name: "jira-client-b", service: "jira", url: "https://mcp.atlassian.com/v2/mcp", state: "sign_in"),
                        .init(name: "github-client-b", service: "github", url: "https://copilot-api.acme.ghe.com/mcp", account: "acme.ghe.com/minh", state: "ok"),
                        .init(name: "figma-client-b", service: "custom", url: "https://mcp.figma.com/mcp", state: "failed"),
                    ]),
                    .init(id: "me", name: "Cá nhân", servers: [.init(name: "notion-ca-nhan", service: "notion", url: "https://mcp.notion.com/mcp", state: "ok")]),
                ],
                projects: [
                    .init(path: "/Users/me/work/client-api", profile: "ca"), .init(path: "/Users/me/work/shop-web", profile: "cb"),
                    .init(path: "/Users/me/work/blog", profile: "me"),
                ],
                everywhere: [.init(name: "notion", shared: true), .init(name: "atlassian", shared: false)]),
            shell: "on", claudeCommand: "/Users/me/.local/share/baton/bin/claude",
            events: [
                Event(atMs: ago(3000), kind: "use", from: "main", to: "g2", cause: "user"),
                Event(atMs: ago(2900), kind: "error", from: "old", result: "đăng nhập bị từ chối"),
                Event(atMs: ago(1500), kind: "switch", from: "g2", to: "key", cause: "auto"),
                Event(atMs: ago(60), kind: "use", from: "g2", to: "main", cause: "user"),
            ]
        )
    }
}
