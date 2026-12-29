import Foundation
import Synchronization

/// An in-memory core for previews and tests. It refuses what the real core refuses.
public final class MockCore: Core {
    private struct State {
        var status: Status
        var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]
    }

    private static let tokenDays = 365

    private let state: Mutex<State>

    public init(_ status: Status = .sample) {
        state = Mutex(State(status: status))
    }

    public func status() async throws -> Status {
        state.withLock { $0.status }
    }

    public func changes() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        continuation.onTermination = { [weak self] _ in
            // The removed value is returned so that it is released outside the lock.
            _ = self?.state.withLock { $0.listeners.removeValue(forKey: id) }
        }
        state.withLock { $0.listeners[id] = continuation }
        continuation.yield()
        return stream
    }

    public func use(_ id: String) async throws {
        try update { status in
            let index = try Self.index(of: id, in: status)
            let event = Event(
                atMs: Int64(Date.now.timeIntervalSince1970 * 1000), kind: "use", from: status.active, to: status.accounts[index].id,
                cause: "user")
            status.active = status.accounts[index].id
            status.events.insert(event, at: 0)
        }
    }

    public func add(name: String, kind: AccountKind, secret: String, created: Date?) async throws {
        try update { status in
            let clean = try Self.freeName(name, in: status, except: nil)
            let tail = try Self.checkSecret(secret, for: kind)
            let age = Int((Date.now.timeIntervalSince(created ?? .now) / 86400).rounded(.down))
            let id = "a" + UUID().uuidString.prefix(8).lowercased()
            status.accounts.append(
                Account(id: id, name: clean, kind: kind, tail: tail, daysLeft: kind == .token ? Self.tokenDays - age : nil))
            if kind == .apiKey, status.backupKey.isEmpty { status.backupKey = id }
        }
    }

    public func replaceSecret(of id: String, with secret: String) async throws {
        try update { status in
            let index = try Self.index(of: id, in: status)
            let kind = status.accounts[index].kind
            status.accounts[index].tail = try Self.checkSecret(secret, for: kind)
            status.accounts[index].proven = false
            status.accounts[index].error = ""
            if kind == .token { status.accounts[index].daysLeft = Self.tokenDays }
        }
    }

    public func rename(_ id: String, to name: String) async throws {
        try update { status in
            let index = try Self.index(of: id, in: status)
            status.accounts[index].name = try Self.freeName(name, in: status, except: id)
        }
    }

    public func remove(_ id: String) async throws {
        try update { status in
            let index = try Self.index(of: id, in: status)
            if status.accounts[index].kind == .login { throw CoreError(Self.isMain) }
            if status.active == id { throw CoreError("This account is in use. Choose another one first") }
            status.accounts.remove(at: index)
            if status.backupKey == id {
                status.backupKey = status.accounts.first { $0.kind == .apiKey }?.id ?? ""
                status.autoSwitch = false
            }
        }
    }

    public func test(_ id: String) async throws {
        try update { status in
            let index = try Self.index(of: id, in: status)
            status.accounts[index].proven = true
            status.accounts[index].error = ""
        }
    }

    public func setWarning(left: Int) async throws {
        try update { status in
            guard (1...50).contains(left) else { throw CoreError("The warning level must be from 1 to 50") }
            status.thresholdLeft = left
            status.autoLeft = min(status.autoLeft, left)
        }
    }

    public func refreshQuota(now: Bool) async throws {
        try update { _ in }
    }

    public func forget(_ login: Login) async throws {
        try update { status in
            guard status.logins.contains(where: { $0.id == login.id && !$0.current }) else {
                throw CoreError("There is no such account, or it is still signed in")
            }
            status.logins.removeAll { $0.id == login.id }
        }
    }

    public func setRefresh(minutes: Int) async throws {
        try update { status in
            guard (0...60).contains(minutes) else { throw CoreError("The number of minutes must be from 0 to 60") }
            status.refreshMin = minutes
        }
    }

    public func stopFallback() async throws {
        try update { $0.fallback = nil }
    }

    public func acceptClaude(_ version: String) async throws {
        try update { $0.pausedClaude = nil }
    }

    public func setShell(on: Bool) async throws { try update {
        $0.shell = on ? "on" : "off"
        $0.shellChosen = true
    } }
    public func syncShell() async throws {}
    public func uninstall(deletingData: Bool) async throws {}
    public func changeMcp(_ change: McpChange) async throws { try update { try $0.mcp.apply(change) } }
    public func githubAccounts() async throws -> [String] { ["github.com/me"] }

    public func setAuto(on: Bool, left: Int?) async throws {
        try update { status in
            if on {
                if status.backupKey.isEmpty { throw CoreError("There is no backup API key. Add an API key first") }
                let left = left ?? status.autoLeft
                guard left >= 1, left <= status.thresholdLeft else {
                    throw CoreError("The automatic level must be from 1 to \(status.thresholdLeft)")
                }
                status.autoLeft = left
            }
            status.autoSwitch = on
        }
    }

    /// Applies `change` completely or not at all, then tells the listeners.
    private func update(_ change: (inout Status) throws -> Void) throws {
        let listeners = try state.withLock { state in
            var status = state.status
            try change(&status)
            state.status = status
            return Array(state.listeners.values)
        }
        for listener in listeners { listener.yield() }
    }

    private static let isMain = "This does not work with the main account. Use /login in Claude"

    private static func index(of id: String, in status: Status) throws -> Int {
        guard let index = status.accounts.firstIndex(where: { $0.id == id }) else { throw CoreError("There is no such account") }
        return index
    }

    private static func freeName(_ name: String, in status: Status, except id: String?) throws -> String {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty || clean.contains(where: { $0.isNewline || $0 == "\t" }) { throw CoreError("This name is not valid") }
        if status.accounts.contains(where: { $0.id != id && ($0.id == clean || $0.name == clean) }) {
            throw CoreError("This name is taken")
        }
        return clean
    }

    /// Answers the last 3 characters, the only part that is kept.
    private static func checkSecret(_ secret: String, for kind: AccountKind) throws -> String {
        let prefix: String
        switch kind {
        case .login: throw CoreError(isMain)
        case .token: prefix = "sk-ant-oat"
        case .apiKey: prefix = "sk-ant-api"
        }
        guard secret.hasPrefix(prefix), secret.count >= prefix.count + 4 else {
            throw CoreError("Wrong kind or missing characters: it must start with \(prefix)")
        }
        return String(secret.suffix(3))
    }
}
