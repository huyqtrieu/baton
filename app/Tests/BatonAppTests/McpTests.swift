import BatonKit
import Foundation
import Testing

@testable import Baton

@MainActor
struct McpTests {
    private let mcp = Mcp(
        profiles: [.init(id: "p1", name: "Client A"), .init(id: "p2", name: "Client B")],
        projects: [.init(path: "/w/api", profile: "p1"), .init(path: "/w/web", profile: "p1")])

    @Test func aProfileSaysWhereItIsUsed() {
        #expect(McpText.usage(of: mcp.profiles[0], in: mcp) == "Used in api, web")
        #expect(McpText.usage(of: mcp.profiles[1], in: mcp) == "Not used by any project yet")
    }

    @Test func similarNamesGetDifferentLetters() {
        #expect(["Client A", "Client B", "My notes", "acme"].map { McpText.letter(.init(id: "p", name: $0)) } == ["A", "B", "N", "A"])
    }

    @Test func aServerSaysWhatToDo() {
        var server = Mcp.Server(name: "github-a", service: "github", url: "https://x/mcp", account: "github.com/me", state: "sign_in")
        let now = Date(timeIntervalSince1970: 7200)
        #expect(McpText.detail(server, now: now) == "gh is not signed in to github.com/me")
        server.state = "ok"
        server.checkedMs = 3_600_000
        #expect(McpText.detail(server, now: now) == "gh is signed in to github.com/me, checked 1 hour ago")
    }

    @Test func connectionsThatLookAlikeShowTheirNames() {
        let jira = Mcp.Server(name: "jira-a", service: "jira", url: "https://j"), custom = Mcp.Server(name: "figma-a", service: "custom", url: "https://t.io/mcp")
        #expect(McpText.title(jira, in: .init(id: "p", name: "A", servers: [jira, custom])) == "Jira")
        #expect(McpText.title(custom, in: .init(id: "p", name: "A", servers: [jira, custom])) == "figma-a")
        let second = Mcp.Server(name: "jira-a-2", service: "jira", url: "https://j")
        #expect(McpText.title(jira, in: .init(id: "p", name: "A", servers: [jira, second])) == "jira-a")
    }

    @Test func aNewServerGoesOnToItsSignIn() async {
        let core = FakeCore()
        core.current.mcp = mcp
        let store = AppStore(core: core)
        await store.refresh()
        #expect(await store.addServer(profile: "p1", service: "jira", name: "", url: "", account: "") == nil)
        #expect(await eventually { store.status?.mcp.profiles[0].servers.first?.state == "ok" })
        #expect(core.calls.contains { $0.contains("signIn") })
    }

    @Test func gitHubIsCheckedInsteadOfSignedInTo() async {
        let core = FakeCore()
        core.current.mcp = mcp
        let store = AppStore(core: core)
        await store.refresh()
        #expect(await store.addServer(profile: "p1", service: "github", name: "", url: "", account: "github.com/me") == nil)
        #expect(await eventually { core.calls.contains { $0.contains("check") } })
        #expect(!core.calls.contains { $0.contains("signIn") })
    }

    @Test func aProblemWithGhIsTold() async {
        let core = FakeCore()
        core.githubFailure = CoreError("There is no gh command")
        #expect(await AppStore(core: core).githubAccounts() == .failure(CoreError("There is no gh command")))
    }

    @Test func onlyOldAnswersAreCheckedAgain() async {
        let core = FakeCore()
        let now = Date(timeIntervalSince1970: 100_000)
        core.current.mcp = Mcp(profiles: [.init(id: "p", name: "A", servers: [
            .init(name: "old", service: "jira", url: "", state: "ok", checkedMs: 90_000_000),
            .init(name: "fresh", service: "jira", url: "", state: "ok", checkedMs: 99_000_000), .init(name: "never", service: "jira", url: ""),
        ])])
        let store = AppStore(core: core)
        await store.refresh()
        await store.recheckServers(at: now)
        #expect(core.calls.filter { $0.contains("check") } == ["mcp check(\"old\")"])
    }

    private func withDefaults(_ body: @MainActor (UserDefaults) async -> Void) async throws {
        let name = "baton-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        await body(defaults)
        defaults.removePersistentDomain(forName: name)
    }

    @Test func theFirstLaunchSetsUpTheShellAndSaysSoUntilAnswered() async throws {
        try await withDefaults { defaults in
            let core = FakeCore()
            core.shellFailure = CoreError("busy")
            let failed = AppStore(core: core)
            await failed.setUpShell(remembering: defaults)
            #expect(!failed.hasSetUpShell && core.calls.contains("shell true"))
            core.shellFailure = nil
            let first = AppStore(core: core)
            await first.setUpShell(remembering: defaults)
            #expect(first.hasSetUpShell && first.status?.shell == "on")
            let second = AppStore(core: core)
            await second.setUpShell(remembering: defaults)
            #expect(second.hasSetUpShell && core.calls.contains("sync"), "the notice was lost with the app")
            #expect(await second.setShell(on: false) == nil)
            #expect(!second.hasSetUpShell)
            let third = AppStore(core: core)
            await third.setUpShell(remembering: defaults)
            #expect(!third.hasSetUpShell && third.status?.shell == "off")
        }
    }

    @Test func turningItOffInAnEarlierVersionStillCounts() async throws {
        try await withDefaults { defaults in
            defaults.set(true, forKey: "hasSetUpShell")
            let core = FakeCore()
            await AppStore(core: core).setUpShell(remembering: defaults)
            #expect(core.current.shell == "off" && core.current.shellChosen && !core.calls.contains("shell true"))
        }
    }

    @Test func theNoticeEndsWhenTheShellIsOff() async throws {
        try await withDefaults { defaults in
            let core = FakeCore()
            let store = AppStore(core: core)
            await store.setUpShell(remembering: defaults)
            #expect(store.showsShellNotice)
            core.current.shell = "off"
            await store.refresh()
            #expect(!store.showsShellNotice)
        }
    }

    @Test func turningTheShellOffAfterAFailedStartIsFinal() async throws {
        try await withDefaults { defaults in
            let core = FakeCore()
            core.shellFailure = CoreError("busy")
            let store = AppStore(core: core)
            await store.setUpShell(remembering: defaults)
            #expect(await store.setShell(on: true) == "busy")
            core.shellFailure = nil
            _ = await store.setShell(on: true)
            _ = await store.setShell(on: false)
            await AppStore(core: core).setUpShell(remembering: defaults)
            #expect(core.current.shell == "off")
        }
    }

    @Test func aCancelledSignInIsNotAFailure() async {
        let core = FakeCore()
        core.testTime = .seconds(30)
        let store = AppStore(core: core)
        let waiting = Task { await store.signIn("a") }
        #expect(await eventually { store.isSigningIn })
        await store.signIn("b")
        #expect(store.actionError == "Another sign-in is still waiting. Finish or cancel it first.")
        store.cancelSignIn()
        await waiting.value
        #expect(!store.isSigningIn && store.actionError == nil)
        #expect(core.calls.last == "status")
    }
}