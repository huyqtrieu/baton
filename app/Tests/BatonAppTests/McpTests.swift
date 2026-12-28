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
        #expect(McpText.usage(of: mcp.profiles[0], in: mcp) == "Dùng ở api, web")
        #expect(McpText.usage(of: mcp.profiles[1], in: mcp) == "Chưa có project nào dùng")
    }

    @Test func similarNamesGetDifferentLetters() {
        #expect(["Client A", "Client B", "Cá nhân", "acme"].map { McpText.letter(.init(id: "p", name: $0)) } == ["A", "B", "N", "A"])
    }

    @Test func aServerSaysWhatToDo() {
        var server = Mcp.Server(name: "github-a", service: "github", url: "https://x/mcp", account: "github.com/me", state: "sign_in")
        #expect(McpText.detail(server) == "gh chưa đăng nhập github.com/me")
        server.state = "ok"
        #expect(McpText.detail(server) == "github.com/me")
        #expect(McpText.title(.init(name: "t-a", service: "custom", url: "https://t.io/mcp")) == "t.io")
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

    @Test func theShellCanBeTurnedOnAndOff() async {
        let core = FakeCore()
        let store = AppStore(core: core)
        await store.refresh()
        await store.setShell(on: true)
        #expect(store.status?.shell == "on" && core.calls.contains("shell true"))
    }

    @Test func theFirstLaunchSetsUpTheShellOnceAndSaysSo() async throws {
        let name = "baton-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let core = FakeCore()
        core.failure = CoreError("bận")
        await AppStore(core: core).setUpShell(remembering: defaults)
        core.failure = nil
        let first = AppStore(core: core)
        await first.setUpShell(remembering: defaults)
        #expect(first.hasSetUpShell && first.status?.shell == "on")
        await first.setShell(on: false)
        let second = AppStore(core: core)
        await second.setUpShell(remembering: defaults)
        #expect(!second.hasSetUpShell && second.status?.shell == "off")
        #expect(core.calls.contains("sync"))
    }

    @Test func aCancelledSignInIsNotAFailure() async {
        let core = FakeCore()
        core.testTime = .seconds(30)
        let store = AppStore(core: core)
        let waiting = Task { await store.signIn("a") }
        #expect(await eventually { store.isSigningIn })
        await store.signIn("b")
        #expect(store.actionError == "Đang chờ một đăng nhập khác. Hãy xong hoặc hủy nó trước.")
        store.cancelSignIn()
        await waiting.value
        #expect(!store.isSigningIn && store.actionError == nil)
        #expect(core.calls.last == "status")
    }
}
