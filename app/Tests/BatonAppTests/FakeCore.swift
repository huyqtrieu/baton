import BatonKit
import Foundation

/// A core driven by the test: it answers from `current`, or waits for `answer` when `manual` is on.
@MainActor
final class FakeCore: Core {
    var current = Status(active: "main", accounts: [Account(id: "main", name: "Main account", kind: .login)])
    var failure: (any Error)?
    var shellFailure: CoreError?
    var githubFailure: CoreError?
    var manual = false
    var testTime = Duration.zero
    private(set) var calls: [String] = []
    private(set) var waiting: [CheckedContinuation<Status, any Error>] = []
    private nonisolated let feed = AsyncStream<Void>.makeStream()

    nonisolated init() {}

    nonisolated func changes() -> AsyncStream<Void> { feed.stream }
    nonisolated func emit() { feed.continuation.yield() }

    func status() async throws -> Status {
        calls.append("status")
        if manual { return try await withCheckedThrowingContinuation { waiting.append($0) } }
        if let failure { throw failure }
        return current
    }

    private func act(_ call: String) throws {
        calls.append(call)
        if let failure { throw failure }
    }

    func use(_ id: String) async throws {
        try act("use \(id)")
        current.active = id
    }
    func add(name: String, kind: AccountKind, secret: String, created: Date?) async throws {
        try act("add \(name) \(kind.rawValue)")
        current.accounts.append(Account(id: "new", name: name, kind: kind))
    }
    func replaceSecret(of id: String, with secret: String) async throws { try act("replace \(id)") }
    func rename(_ id: String, to name: String) async throws { try act("rename \(id) \(name)") }
    func test(_ id: String) async throws {
        try act("test \(id)")
        try await Task.sleep(for: testTime)
    }
    func remove(_ id: String) async throws { try act("remove \(id)") }
    func setWarning(left: Int) async throws { try act("warn \(left)") }
    func acceptClaude(_ version: String) async throws { try act("accept \(version)") }
    func refreshQuota(now: Bool) async throws { try act("refresh \(now)") }
    func forget(_ login: Login) async throws { try act("forget \(login.id)") }
    func setRefresh(minutes: Int) async throws { try act("every \(minutes)") }
    func setShell(on: Bool) async throws {
        try act("shell \(on)")
        if let shellFailure { throw shellFailure }
        current.shell = on ? "on" : "off"
        current.shellChosen = true
    }
    func syncShell() async throws { try act("sync") }
    func uninstall(deletingData: Bool) async throws { try act("uninstall \(deletingData)") }
    func githubAccounts() async throws -> [String] {
        if let githubFailure { throw githubFailure }
        return ["github.com/me"]
    }
    func changeMcp(_ change: McpChange) async throws {
        try act("mcp \(change)")
        if case .signIn = change { try await Task.sleep(for: testTime) }
        try current.mcp.apply(change)
    }
    func stopFallback() async throws { try act("stop") }
    func setAuto(on: Bool, left: Int?) async throws { try act("auto \(on) \(left.map(String.init) ?? "-")") }
}

/// Lets other main-actor tasks run until `condition` holds.
@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<2000 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(1))
    }
    return condition()
}
