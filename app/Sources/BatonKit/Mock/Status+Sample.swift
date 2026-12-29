extension Status {
    /// Made-up data for previews and tests; the same cases as the test fixture status.json.
    public static let sample = Status(
        active: "a1",
        backupKey: "a3",
        accounts: [
            Account(
                id: "main", name: "Account chính", kind: .login, proven: true,
                quota: Quota(
                    fiveHour: Window(left: 93, resetsAt: 4_000_000_000), sevenDay: Window(left: 41, resetsAt: 4_000_400_000),
                    updatedMs: 1_798_394_400_000)),
            Account(
                id: "a1", name: "Client A", kind: .token, tail: "7Qx", proven: true, daysLeft: 14,
                quota: Quota(fiveHour: Window(left: 8, resetsAt: 4_000_000_000), sevenDay: nil, updatedMs: 1_798_394_400_000)),
            Account(id: "a2", name: "Cũ", kind: .token, tail: "x12", error: "đăng nhập bị từ chối", daysLeft: -3),
            Account(id: "a3", name: "API", kind: .apiKey, tail: "9fK"),
        ],
        sessions: [
            Session(id: "s1", cwd: "/Users/me/work/api", account: "a1", busy: true, idleSinceMs: 0),
            Session(id: "s2", cwd: "/Users/me/work/web", account: "main", busy: false, idleSinceMs: 1_798_394_000_000),
        ],
        logins: [
            Login(
                tool: "antigravity", email: "a@example.com", current: true,
                limits: [Limit(group: "Gemini", minutes: 300, left: 72, resetsAt: 4_000_000_000)], updatedMs: 1_798_394_400_000),
            Login(tool: "codex", email: "", current: true, problem: "Đang dùng API key, không có quota"),
        ],
        mcp: Mcp(
            profiles: [.init(id: "p1", name: "Client A", servers: [.init(name: "jira-client-a", service: "jira", url: "https://mcp.atlassian.com/v2/mcp", state: "sign_in", checkedMs: 1_798_394_400_000)])],
            projects: [.init(path: "/Users/me/work/api", profile: "p1")], everywhere: [.init(name: "notion", shared: false)]),
        events: [Event(atMs: 1_798_394_300_000, kind: "use", from: "main", to: "a1", cause: "user")],
        stateDir: "/Users/me/.local/state/baton")
}
