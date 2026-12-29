import BatonKit
import Foundation
import Observation

/// The only state shared by the window, the settings and the menu bar.
@MainActor @Observable
final class AppStore {
    enum Request: Hashable {
        case use(String), add, forget(String), quota, interval, replace(String), rename(String), remove(String), test(String), warning, auto, stop, shell, uninstall, mcp(McpChange)
    }

    enum Check: Equatable { case works, failed(String) }

    static let unknownFailure = "Could not reach the Baton core. Try again."

    /// The last good answer. It is out of date while `loadError` is set.
    private(set) var status: Status?
    private(set) var loadedAt: Date?
    private(set) var loadError: String?
    /// The last failure of an action that has no form of its own.
    private(set) var actionError: String?
    /// Moves on its own, so ages and passed resets show without a new answer.
    private(set) var now = Date()
    /// What the last connection test of each account showed, for this run of the app.
    private(set) var checks: [String: Check] = [:]
    private var running: Set<Request> = []

    var isStale: Bool { loadError != nil }

    @ObservationIgnored private let core: any Core
    /// When the app last asked for new quota numbers on its own.
    @ObservationIgnored private var lookedAt: Date?
    @ObservationIgnored private var asked = 0
    @ObservationIgnored private var signingIn: Task<Void, any Error>?
    @ObservationIgnored private var answered = 0
    /// After that nothing is asked any more, because the core would create its folders again.
    @ObservationIgnored private var isUninstalled = false

    init(core: any Core) { self.core = core }

    func isRunning(_ request: Request) -> Bool { running.contains(request) }
    func dismissActionError() { actionError = nil }
    /// For a failure whose own form is gone.
    func show(problem: String) { actionError = problem }

    /// Reloads on every change until cancelled, and listens again if the core stops telling.
    func follow() async {
        while !Task.isCancelled {
            for await _ in core.changes() { await refresh() }
            try? await Task.sleep(for: .seconds(5))
        }
    }

    func keepTime() async {
        while !Task.isCancelled {
            now = Date()
            try? await Task.sleep(for: .seconds(20))
        }
    }

    /// Asks for new quota numbers at the interval the user chose. A new interval counts at the next tick.
    func trackQuota() async {
        while !Task.isCancelled {
            await refreshQuotaIfDue(at: Date())
            try? await Task.sleep(for: .seconds(10))
        }
    }

    /// A failure stays silent: the old number is still shown with its age, and the next look may work.
    func refreshQuotaIfDue(at date: Date) async {
        guard let minutes = status?.refreshMin else { return }
        // The first look finds out who is signed in, even without an interval.
        if let lookedAt, minutes == 0 || date.timeIntervalSince(lookedAt) < Double(minutes) * 60 { return }
        await look(at: date)
    }

    /// The user came back to the app, perhaps after signing in to another account.
    func comeBack(at date: Date) async {
        guard status != nil else { return }
        if let lookedAt, date.timeIntervalSince(lookedAt) < 30 { return }
        await look(at: date)
    }

    private func look(at date: Date) async {
        guard !isRunning(.quota) else { return }
        lookedAt = date
        _ = await run(.quota) { try await $0.refreshQuota(now: false) }
    }

    func refresh() async {
        guard !isUninstalled else { return }
        asked += 1
        let mine = asked
        var answer: Status?
        var problem: String?
        do {
            let loaded = try await core.status()
            if loaded.version > 1 {
                problem = "This data is from a newer Baton. Update the app."
            } else {
                answer = loaded
            }
        } catch {
            problem = Self.sentence(error)
        }
        // A slow old answer must not cover a newer one.
        guard mine > answered else { return }
        answered = mine
        loadError = problem
        now = Date()
        if let answer {
            status = answer
            loadedAt = now
        }
    }

    @discardableResult
    func use(_ id: String) async -> Bool { await runShowingError(.use(id)) { try await $0.use(id) } }

    @discardableResult
    func stopFallback() async -> Bool { await runShowingError(.stop) { try await $0.stopFallback() } }

    func refreshQuotaNow() async { _ = await runShowingError(.quota) { try await $0.refreshQuota(now: true) } }

    func test(_ id: String) async {
        guard !isRunning(.test(id)) else { return }
        checks[id] = nil
        let problem = await run(.test(id)) { try await $0.test(id) }
        checks[id] = problem.map(Check.failed) ?? .works
    }

    @discardableResult
    func remove(_ id: String) async -> Bool { await runShowingError(.remove(id)) { try await $0.remove(id) } }

    @discardableResult
    func forget(_ login: Login) async -> Bool { await runShowingError(.forget(login.id)) { try await $0.forget(login) } }

    // The calls below return the sentence to show next to their own form, or nil when done.

    func add(name: String, kind: AccountKind, secret: String, created: Date?) async -> String? {
        let known = Set(status?.accounts.map(\.id) ?? [])
        let problem = await run(.add) { try await $0.add(name: name, kind: kind, secret: secret, created: created) }
        // Tried at once, so that a wrong secret shows now and not in the middle of work.
        if problem == nil, let new = status?.accounts.first(where: { !known.contains($0.id) }) { Task { await test(new.id) } }
        return problem
    }

    func replaceSecret(of id: String, with secret: String) async -> String? {
        checks[id] = nil
        let problem = await run(.replace(id)) { try await $0.replaceSecret(of: id, with: secret) }
        if problem == nil {
            Task {
                // A test that is still running is about the old secret.
                while isRunning(.test(id)) { try? await Task.sleep(for: .milliseconds(100)) }
                await test(id)
            }
        }
        return problem
    }

    func rename(_ id: String, to name: String) async -> String? { await run(.rename(id)) { try await $0.rename(id, to: name) } }
    func setWarning(left: Int) async -> String? { await run(.warning) { try await $0.setWarning(left: left) } }
    func setRefresh(minutes: Int) async -> String? { await run(.interval) { try await $0.setRefresh(minutes: minutes) } }
    func setAuto(on: Bool, left: Int?) async -> String? { await run(.auto) { try await $0.setAuto(on: on, left: left) } }
    func acceptClaude(_ version: String) async -> String? { await run(.auto) { try await $0.acceptClaude(version) } }

    func setShell(on: Bool) async -> String? {
        let problem = await run(.shell) { try await $0.setShell(on: on) }
        if problem == nil { dismissShellNotice() }
        return problem
    }

    func uninstall(deletingData: Bool) async -> String? {
        await run(.uninstall) {
            try await $0.uninstall(deletingData: deletingData)
            isUninstalled = true
        }
    }

    /// Whether the app has set up the shell by itself and the user has not answered yet.
    private(set) var hasSetUpShell = false
    @ObservationIgnored private var defaults: UserDefaults?

    /// The user may have turned it off in Terminal meanwhile.
    var showsShellNotice: Bool { hasSetUpShell && status?.shell != "off" }

    func dismissShellNotice() {
        hasSetUpShell = false
        defaults?.removeObject(forKey: Self.noticeKey)
    }

    /// At launch: turns Baton on for `claude` when nobody has chosen yet, otherwise only brings the
    /// installed command up to date. A failure stays silent and is tried again at the next launch.
    func setUpShell(remembering defaults: UserDefaults) async {
        self.defaults = defaults
        hasSetUpShell = defaults.bool(forKey: Self.noticeKey)
        if status == nil { await refresh() }
        guard let status else { return }
        guard status.shell == "off", !status.shellChosen else {
            try? await core.syncShell()
            return
        }
        // An earlier version remembered only here that it had set up the shell, so "off" was a choice.
        if defaults.bool(forKey: Self.earlierKey) {
            _ = await setShell(on: false)
            return
        }
        guard await setShell(on: true) == nil else { return }
        hasSetUpShell = true
        defaults.set(true, forKey: Self.noticeKey)
    }

    private static let noticeKey = "showsShellNotice"
    private static let earlierKey = "hasSetUpShell"

    func change(_ change: McpChange) async -> String? { await run(.mcp(change)) { try await $0.changeMcp(change) } }

    /// The same, for a control without a place of its own for the sentence.
    func changeShowingError(_ change: McpChange) async { _ = await runShowingError(.mcp(change)) { try await $0.changeMcp(change) } }

    /// Adds a connection and goes on to its sign-in page. GitHub needs none, so it is only checked.
    func addServer(profile: String, service: String, name: String, url: String, account: String) async -> String? {
        let known = Set(status?.mcp.profiles.flatMap(\.servers).map(\.name) ?? [])
        let problem = await change(.addServer(profile: profile, service: service, name: name, url: url, account: account))
        if problem == nil, let new = status?.mcp.profiles.flatMap(\.servers).first(where: { !known.contains($0.name) }) {
            Task { if service == "github" { await changeShowingError(.check(new.name)) } else { await signIn(new.name) } }
        }
        return problem
    }

    var isSigningIn: Bool { running.contains { if case .mcp(.signIn) = $0 { true } else { false } } }

    func signIn(_ name: String) async {
        guard !isSigningIn else { return actionError = "Another sign-in is still waiting. Finish or cancel it first." }
        // A task of its own, so that cancelling it does not stop the reload afterwards.
        let task = Task { [core] in try await core.changeMcp(.signIn(name)) }
        signingIn = task
        _ = await runShowingError(.mcp(.signIn(name))) { _ in try await task.value }
        signingIn = nil
    }

    /// False when there was none.
    @discardableResult
    func cancelSignIn() -> Bool {
        signingIn?.cancel()
        return signingIn != nil
    }

    func githubAccounts() async -> Result<[String], CoreError> {
        do { return .success(try await core.githubAccounts()) } catch { return .failure(CoreError(Self.sentence(error))) }
    }

    /// Checks again what was last checked long ago, one after the other. A failure stays silent: the
    /// row still says how old its answer is.
    func recheckServers(at date: Date) async {
        for server in status?.mcp.profiles.flatMap(\.servers) ?? [] where server.checkedMs > 0 && date.timeIntervalSince(server.checked) > 3600 {
            if Task.isCancelled { return }
            guard !isSigningIn, !isRunning(.mcp(.check(server.name))) else { continue }
            _ = await change(.check(server.name))
        }
    }

    func isMoving(_ project: Mcp.Project) -> Bool {
        running.contains { if case .mcp(.setProject(project.path, _)) = $0 { true } else { $0 == .mcp(.clearProject(project.path)) } }
    }

    /// Does nothing unless automatic use is on, so a late change can not turn spending back on.
    func setAutoThreshold(left: Int) async -> String? {
        guard status?.autoSwitch == true, !isRunning(.auto) else { return nil }
        return await setAuto(on: true, left: left)
    }

    private func runShowingError(_ request: Request, _ body: (any Core) async throws -> Void) async -> Bool {
        guard !isRunning(request) else { return false }
        actionError = await run(request, body)
        return actionError == nil
    }

    /// The request counts as running until the new state is loaded, so a control never shows the old value as done.
    private func run(_ request: Request, _ body: (any Core) async throws -> Void) async -> String? {
        guard !isUninstalled else { return "Baton is already uninstalled. Quit it and delete the app." }
        guard running.insert(request).inserted else { return "Still working, wait a moment." }
        defer { running.remove(request) }
        var problem: String?
        do { try await body(core) } catch is CancellationError {} catch { problem = Self.sentence(error) }
        await refresh()
        return problem
    }

    /// Only the core's own sentences are fit to show.
    private static func sentence(_ error: any Error) -> String { (error as? CoreError)?.message ?? unknownFailure }
}