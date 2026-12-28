import Foundation

/// Everything the app may ask of the core. The app holds no rules of its own.
public protocol Core: Sendable {
    func status() async throws -> Status
    /// Emits whenever the core's state may have changed, and once at the start.
    func changes() -> AsyncStream<Void>
    func use(_ id: String) async throws
    /// `secret` goes to the core's stdin and is never kept, logged or passed as an argument.
    func add(name: String, kind: AccountKind, secret: String, created: Date?) async throws
    func replaceSecret(of id: String, with secret: String) async throws
    func rename(_ id: String, to name: String) async throws
    func remove(_ id: String) async throws
    /// Tries the account for real with one tiny question to Claude; throws the reason when it does not work.
    func test(_ id: String) async throws
    func setWarning(left: Int) async throws
    /// Asks Claude for new quota numbers. `now` also asks for the ones that are not old yet.
    func refreshQuota(now: Bool) async throws
    /// Takes a plan that is no longer signed in off the list.
    func forget(_ login: Login) async throws
    /// 0 turns the regular refresh off.
    func setRefresh(minutes: Int) async throws
    func setAuto(on: Bool, left: Int?) async throws
    /// Ends the fallback in progress; automatic use stays on for the next time.
    func stopFallback() async throws
    /// Lets automatic use run with a Claude version Baton was not tested with.
    func acceptClaude(_ version: String) async throws
    /// Makes `claude` in new terminals go through Baton, or not any more.
    func setShell(on: Bool) async throws
    /// Brings the installed command up to date with this app; does nothing for a user who never turned it on.
    func syncShell() async throws
    func changeMcp(_ change: McpChange) async throws
    /// "host/login" of every account signed in to the GitHub command `gh`.
    func githubAccounts() async throws -> [String]
}

/// The core refused or failed; `message` is one Vietnamese sentence to show as it is.
public struct CoreError: Error, Equatable, LocalizedError, Sendable {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}
