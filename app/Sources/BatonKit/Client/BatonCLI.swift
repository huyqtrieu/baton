import Foundation

/// The real core: runs the `baton` binary as docs/app-contract.md describes.
public struct BatonCLI: Core {
    static let supportedVersion = 1
    /// The core itself gives Claude 60 seconds.
    static let testTimeout = Duration.seconds(70)
    /// Claude is asked for one account after the other.
    static let refreshTimeout = Duration.seconds(600)
    /// Time for the user to unlock the Keychain. Stopping the core half way would leave the secret there alone.
    static let keychainTimeout = Duration.seconds(120)
    /// The core itself waits 5 minutes for the user to sign in.
    static let signInTimeout = Duration.seconds(330)
    /// The core asks a new zsh twice, and waits up to 10 seconds each time.
    static let shellTimeout = Duration.seconds(60)
    static let failed = "Something went wrong in Baton. Try again."
    static let timedOut = "Baton does not answer. Try again."
    static let damaged = "The Baton app is damaged. Install it again."
    static let outdated = "This data is from a newer Baton. Update the app."
    static let unreadable = "Could not read the Baton status. Try again."
    static let mainLogin = "The main account cannot be added. Use /login in Claude."

    private let executable: URL
    private let environment: [String: String]?
    private let directories: [URL]
    private let timeout: Duration
    private let tick: Duration

    /// `environment` replaces the app's own environment when given.
    public init(executable: URL, environment: [String: String]? = nil) {
        let home = (environment ?? ProcessInfo.processInfo.environment)["HOME"] ?? NSHomeDirectory()
        let directories = [".local/state/baton", ".config/baton"].map { URL(filePath: home).appending(path: $0) }
        self.init(executable: executable, environment: environment, directories: directories)
    }

    init(
        executable: URL, environment: [String: String]?, directories: [URL], timeout: Duration = .seconds(15),
        tick: Duration = .seconds(60)
    ) {
        self.executable = executable
        self.environment = environment
        self.directories = directories
        self.timeout = timeout
        self.tick = tick
    }

    public func status() async throws -> Status {
        struct Header: Decodable { var version: Int }
        let output = try await run(["status", "--json"])
        guard let header = try? JSONDecoder().decode(Header.self, from: output) else { throw CoreError(Self.unreadable) }
        if header.version > Self.supportedVersion { throw CoreError(Self.outdated) }
        guard let status = try? JSONDecoder().decode(Status.self, from: output) else { throw CoreError(Self.unreadable) }
        return status
    }

    public func changes() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        Watcher(directories: directories, tick: tick, continuation: continuation).start()
        return stream
    }

    public func use(_ id: String) async throws {
        try await run(["use"], positional: [id])
    }

    public func add(name: String, kind: AccountKind, secret: String, created: Date?) async throws {
        var options: [String]
        switch kind {
        case .login: throw CoreError(Self.mainLogin)
        case .token: options = ["--token", "--stdin"]
        case .apiKey: options = ["--api-key", "--stdin"]
        }
        if kind == .token, let created { options += ["--created", Self.day(created)] }
        try await run(["account", "add"], positional: [name], options: options, secret: secret, timeout: max(timeout, Self.keychainTimeout))
    }

    public func replaceSecret(of id: String, with secret: String) async throws {
        try await run(["account", "token"], positional: [id], options: ["--stdin"], secret: secret, timeout: max(timeout, Self.keychainTimeout))
    }

    public func rename(_ id: String, to name: String) async throws {
        try await run(["account", "rename"], positional: [id, name])
    }

    public func remove(_ id: String) async throws {
        try await run(["account", "remove"], positional: [id], timeout: max(timeout, Self.keychainTimeout))
    }

    public func test(_ id: String) async throws {
        try await run(["account", "test"], positional: [id], timeout: max(timeout, Self.testTimeout))
    }

    public func setWarning(left: Int) async throws {
        try await run(["warn-at"], positional: [String(left)])
    }

    public func refreshQuota(now: Bool) async throws {
        try await run(["refresh"], options: now ? ["--now"] : [], timeout: max(timeout, Self.refreshTimeout))
    }

    public func forget(_ login: Login) async throws {
        try await run(["forget"], positional: [login.tool, login.email])
    }

    public func setRefresh(minutes: Int) async throws {
        try await run(["refresh-every"], positional: [String(minutes)])
    }

    public func stopFallback() async throws {
        try await run(["auto", "stop"])
    }

    public func acceptClaude(_ version: String) async throws {
        try await run(["auto", "accept"], positional: [version])
    }

    public func setAuto(on: Bool, left: Int?) async throws {
        guard on else { return _ = try await run(["auto", "off"]) }
        try await run(["auto", "on"], options: left.map { ["--at", String($0)] } ?? [])
    }

    public func setShell(on: Bool) async throws { try await run(["shell", on ? "on" : "off"], timeout: max(timeout, Self.shellTimeout)) }
    public func syncShell() async throws { try await run(["shell", "sync"], timeout: max(timeout, Self.shellTimeout)) }

    public func uninstall(deletingData: Bool) async throws {
        // Signing out of the MCP connections takes a few seconds each.
        try await run(["uninstall"], options: deletingData ? ["--all"] : [], timeout: max(timeout, Self.signInTimeout))
    }

    public func changeMcp(_ change: McpChange) async throws {
        let long = max(timeout, Self.signInTimeout)
        switch change {
        case .addProfile(let name): try await run(["mcp", "profile-add"], positional: [name])
        case .renameProfile(let id, let name): try await run(["mcp", "profile-rename"], positional: [id, name])
        case .removeProfile(let id): try await run(["mcp", "profile-remove"], positional: [id], timeout: long)
        case .addServer(let profile, let service, let name, let url, let account):
            var options: [String] = []
            for (flag, value) in [("--name", name), ("--url", url), ("--account", account)] where !value.isEmpty { options.append("\(flag)=\(value)") }
            try await run(["mcp", "add"], positional: [profile, service], options: options)
        case .signIn(let name): try await run(["mcp", "login"], positional: [name], timeout: long)
        case .check(let name): try await run(["mcp", "check"], positional: [name], timeout: max(timeout, Self.testTimeout))
        case .removeServer(let name): try await run(["mcp", "remove"], positional: [name], timeout: long)
        case .setProject(let path, let profile): try await run(["project", "set"], positional: [path, profile])
        case .clearProject(let path): try await run(["project", "clear"], positional: [path])
        case .share(let name, let on): try await run(["mcp", "share"], positional: [name], options: on ? [] : ["--off"])
        case .connectors(let on): try await run(["mcp", "connectors"], options: on ? [] : ["--off"])
        }
    }

    public func githubAccounts() async throws -> [String] {
        let output = try await run(["mcp", "gh-accounts"], timeout: max(timeout, Self.testTimeout))
        guard let accounts = try? JSONDecoder().decode([String].self, from: output) else { throw CoreError(Self.unreadable) }
        return accounts
    }

    /// The calendar day as yyyy-MM-dd, whatever calendar and language the user has chosen.
    static func day(_ date: Date, in zone: TimeZone = .current) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = zone
        format.dateFormat = "yyyy-MM-dd"
        return format.string(from: date)
    }

    @discardableResult
    private func run(_ command: [String], positional: [String] = [], options: [String] = [], secret: String? = nil, timeout: Duration? = nil) async throws -> Data {
        let dashed = positional.contains { $0.hasPrefix("-") }
        let arguments = command + (dashed ? options + ["--"] + positional : positional + options)
        let result: Child.Result
        do {
            result = try await Child.run(
                executable, arguments, environment: environment, input: secret.map { Data(($0 + "\n").utf8) }, timeout: timeout ?? self.timeout)
        } catch Child.Failure.timedOut {
            throw CoreError(Self.timedOut)
        } catch Child.Failure.launch {
            throw CoreError(Self.damaged)
        }
        guard result.status == 0 else { throw CoreError(Self.message(result.errors, hiding: secret)) }
        return result.output
    }

    private static func message(_ errors: Data, hiding secret: String?) -> String {
        let text = String(decoding: errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return failed }
        if let secret, !secret.isEmpty, text.contains(secret) { return failed }
        return text
    }
}
