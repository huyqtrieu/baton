import Foundation
import Testing

@testable import BatonKit

private let token = "sk-ant-oat01-CANARY7Qx"

/// A call on the core and the arguments it must turn into.
struct Call: Sendable {
    var arguments: [String]
    var make: @Sendable (BatonCLI) async throws -> Void

    init(_ arguments: [String], _ make: @escaping @Sendable (BatonCLI) async throws -> Void) {
        self.arguments = arguments
        self.make = make
    }
}

private func failure(_ body: () async throws -> Void) async -> CoreError? {
    do {
        try await body()
        return nil
    } catch { return error as? CoreError }
}

@Test(arguments: [
    Call(["use", "a1"]) { try await $0.use("a1") },
    Call(["account", "rename", "a1", "Client B"]) { try await $0.rename("a1", to: "Client B") },
    Call(["account", "rename", "--", "a1", "-b"]) { try await $0.rename("a1", to: "-b") },
    Call(["account", "test", "a1"]) { try await $0.test("a1") },
    Call(["account", "remove", "a1"]) { try await $0.remove("a1") },
    Call(["warn-at", "15"]) { try await $0.setWarning(left: 15) },
    Call(["auto", "on"]) { try await $0.setAuto(on: true, left: nil) },
    Call(["auto", "on", "--at", "7"]) { try await $0.setAuto(on: true, left: 7) },
    Call(["auto", "stop"]) { try await $0.stopFallback() },
    Call(["auto", "off"]) { try await $0.setAuto(on: false, left: 7) },
    Call(["shell", "on"]) { try await $0.setShell(on: true) },
    Call(["shell", "off"]) { try await $0.setShell(on: false) },
    Call(["shell", "sync"]) { try await $0.syncShell() },
    Call(["uninstall"]) { try await $0.uninstall(deletingData: false) },
    Call(["uninstall", "--all"]) { try await $0.uninstall(deletingData: true) },
    Call(["mcp", "profile-add", "A"]) { try await $0.changeMcp(.addProfile("A")) },
    Call(["mcp", "profile-rename", "p1", "B"]) { try await $0.changeMcp(.renameProfile("p1", to: "B")) },
    Call(["mcp", "profile-remove", "p1"]) { try await $0.changeMcp(.removeProfile("p1")) },
    Call(["mcp", "add", "p1", "custom", "--name=x", "--url=https://x"]) {
        try await $0.changeMcp(.addServer(profile: "p1", service: "custom", name: "x", url: "https://x", account: ""))
    },
    Call(["mcp", "add", "p1", "github", "--account=github.com/me"]) {
        try await $0.changeMcp(.addServer(profile: "p1", service: "github", name: "", url: "", account: "github.com/me"))
    },
    Call(["mcp", "login", "s"]) { try await $0.changeMcp(.signIn("s")) },
    Call(["mcp", "check", "s"]) { try await $0.changeMcp(.check("s")) },
    Call(["mcp", "remove", "s"]) { try await $0.changeMcp(.removeServer("s")) },
    Call(["mcp", "share", "s"]) { try await $0.changeMcp(.share("s", true)) },
    Call(["mcp", "share", "s", "--off"]) { try await $0.changeMcp(.share("s", false)) },
    Call(["mcp", "connectors"]) { try await $0.changeMcp(.connectors(true)) },
    Call(["mcp", "connectors", "--off"]) { try await $0.changeMcp(.connectors(false)) },
    Call(["project", "set", "/w", "p1"]) { try await $0.changeMcp(.setProject("/w", profile: "p1")) },
    Call(["project", "clear", "/w"]) { try await $0.changeMcp(.clearProject("/w")) },
])
func passesArguments(call: Call) async throws {
    let fake = try FakeBaton()
    try await call.make(fake.cli())
    #expect(try fake.arguments == call.arguments)
    #expect(try fake.stdin == "")
}

@Test(arguments: [
    Call(["account", "add", "Client A", "--token", "--stdin"]) { try await $0.add(name: "Client A", kind: .token, secret: token, created: nil) },
    Call(["account", "add", "$(id) 'x'", "--api-key", "--stdin"]) { try await $0.add(name: "$(id) 'x'", kind: .apiKey, secret: token, created: nil) },
    Call(["account", "add", "--token", "--stdin", "--", "-tên"]) { try await $0.add(name: "-tên", kind: .token, secret: token, created: nil) },
    Call(["account", "token", "a1", "--stdin"]) { try await $0.replaceSecret(of: "a1", with: token) },
])
func sendsSecretsOnlyToStdin(call: Call) async throws {
    let fake = try FakeBaton()
    try await call.make(fake.cli())
    #expect(try fake.arguments == call.arguments)
    #expect(try !fake.text("baton.args").contains("CANARY"))
    #expect(try fake.stdin == token + "\n")
}

@Test func passesTheCreationDay() async throws {
    let fake = try FakeBaton()
    let day = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 3, day: 5, hour: 23)))
    try await fake.cli().add(name: "A", kind: .token, secret: token, created: day)
    #expect(try fake.arguments == ["account", "add", "A", "--token", "--stdin", "--created", "2026-03-05"])
}

@Test func createdDayFollowsTheUsersTimeZone() throws {
    let lateInUTC = Date(timeIntervalSince1970: 1_767_205_800)  // 2025-12-31 18:30 UTC
    #expect(BatonCLI.day(lateInUTC, in: try #require(TimeZone(identifier: "Asia/Ho_Chi_Minh"))) == "2026-01-01")
    #expect(BatonCLI.day(lateInUTC, in: .gmt) == "2025-12-31")
}

@Test func refusesToAddTheMainLogin() async throws {
    let fake = try FakeBaton()
    #expect(await failure { try await fake.cli().add(name: "A", kind: .login, secret: token, created: nil) } != nil)
    #expect(!FileManager.default.fileExists(atPath: fake.dir.appending(path: "baton.args").path))
}

@Test func readsStatusEvenWhenBothOutputsAreBig() async throws {
    let fake = try FakeBaton("head -c 1000000 /dev/zero | tr '\\0' x >&2; cat \"$0.json\"")
    var status = Status.sample
    status.accounts[1].name = String(repeating: "n", count: 1_000_000)
    try JSONEncoder().encode(status).write(to: fake.dir.appending(path: "baton.json"))
    #expect(try await fake.cli().status() == status)
    #expect(try fake.arguments == ["status", "--json"])
}

@Test func asksForAnUpdateWhenStatusIsNewer() async throws {
    let fake = try FakeBaton("echo '{\"version\": 2}'")
    let error = await failure { _ = try await fake.cli().status() }
    #expect(error?.message.contains("Update") == true)
}

@Test func reportsUnreadableStatus() async throws {
    let fake = try FakeBaton("echo nonsense")
    #expect(await failure { _ = try await fake.cli().status() } == CoreError(BatonCLI.unreadable))
}

@Test func showsTheCoresOwnSentence() async throws {
    let fake = try FakeBaton("echo '  This name is taken ' >&2; exit 1")
    #expect(await failure { try await fake.cli().use("a1") } == CoreError("This name is taken"))
}

@Test func hasASentenceForSilentFailures() async throws {
    let fake = try FakeBaton("exit 3")
    #expect(await failure { try await fake.cli().use("a1") } == CoreError(BatonCLI.failed))
}

@Test func neverShowsASecretFromStderr() async throws {
    let fake = try FakeBaton("cat \"$0.stdin\" >&2; exit 1")
    let error = await failure { try await fake.cli().replaceSecret(of: "a1", with: token) }
    #expect(error == CoreError(BatonCLI.failed))
}

@Test func reportsAMissingBinary() async throws {
    let fake = try FakeBaton()
    let cli = BatonCLI(executable: fake.dir.appending(path: "missing"))
    #expect(await failure { try await cli.use("a1") }?.message.contains("Install it again") == true)
}

@Test func survivesAChildThatIgnoresStdin() async throws {
    // The test runner may ignore SIGPIPE; the app does not.
    signal(SIGPIPE, SIG_DFL)
    let secret = token + String(repeating: "x", count: 1_000_000)
    let fine = try FakeBaton("exit 0", recording: false)
    try await fine.cli().replaceSecret(of: "a1", with: secret)
    let refused = try FakeBaton("exec 0<&-; echo không >&2; exit 1", recording: false)
    #expect(await failure { try await refused.cli().replaceSecret(of: "a1", with: secret) } == CoreError("không"))
}

private func childIsGone(_ fake: FakeBaton) async throws -> Bool {
    let pid = try #require(pid_t(try fake.text("baton.pid").trimmingCharacters(in: .whitespacesAndNewlines)))
    return await eventually { kill(pid, 0) != 0 }
}

/// Ignores SIGTERM, so only the follow-up SIGKILL ends it.
private let stubborn = "trap '' TERM; echo $$ > \"$0.pid\"; exec sleep 30"

@Test func timesOutAndStopsTheChild() async throws {
    let fake = try FakeBaton(stubborn)
    let start = ContinuousClock.now
    #expect(await failure { try await fake.cli(timeout: .seconds(3)).use("a1") } == CoreError(BatonCLI.timedOut))
    #expect(ContinuousClock.now - start < .seconds(10))
    #expect(try await childIsGone(fake))
}

@Test func cancellingStopsTheChild() async throws {
    let fake = try FakeBaton("echo $$ > \"$0.pid\"; exec sleep 30")
    let task = Task { try await fake.cli().use("a1") }
    #expect(await eventually { (try? fake.text("baton.pid"))?.isEmpty == false })
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try await childIsGone(fake))
}

@Test func aCancelledTaskStartsNothing() async throws {
    let fake = try FakeBaton()
    let task = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        try await fake.cli().use("a1")
    }
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(!FileManager.default.fileExists(atPath: fake.dir.appending(path: "baton.args").path))
}
