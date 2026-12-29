import BatonKit
import Foundation
import Testing

@testable import Baton

@MainActor
struct LoginTests {
    private let now = Date(timeIntervalSince1970: 1000)
    private let login = Login(
        tool: "antigravity", email: "a@example.com", current: true,
        limits: [
            Limit(group: "Gemini", minutes: 10_080, left: 40, resetsAt: 5000), Limit(group: "Gemini", minutes: 300, left: 70, resetsAt: 2000),
            Limit(group: "Claude/GPT", minutes: 300, left: 100, resetsAt: 0), Limit(group: "Claude/GPT", minutes: 10_080, left: 3, resetsAt: 900),
        ])

    @Test func groupsKeepTheirOrderAndDropWindowsThatHaveReset() {
        let groups = login.groups(at: now)
        #expect(groups.map(\.name) == ["Gemini", "Claude/GPT"])
        #expect(groups[0].limits.map(\.minutes) == [300, 10_080])
        #expect(groups[1].limits.map(\.left) == [100])
    }

    @Test func spansUseTheLargestUnitThatFits() {
        #expect([0, 45, 300, 1440, 43_200].map(LoginText.span) == ["the current window", "45 minutes", "5 hours", "1 day", "30 days"])
        #expect([0, 45, 300, 1440, 10_080].map(LoginText.window) == ["current window", "45-minute window", "5-hour window", "1-day window", "7-day window"])
    }

    @Test func theMainAccountSaysWhoItIs() {
        let main = Account(id: "main", name: "Main account", kind: .login)
        var status = Status(active: "main", accounts: [main], logins: [Login(tool: "claude", email: "a@example.com", current: true), Login(tool: "claude", email: "b@example.com", current: false)])
        #expect(AccountText.kind(main, in: status) == "Signed in to Claude Code, a@example.com")
        #expect(status.otherLogins.map(\.email) == ["b@example.com"])
        #expect(status.shownName(main) == "a@example.com")
        #expect(status.shownName(Account(id: "main", name: "Company", kind: .login)) == "Company")
        status.logins = []
        #expect(status.shownName(main) == "Main account")
        #expect(AccountText.kind(main, in: status) == "Signed in to Claude Code")
    }

    @Test func aToolWithoutAnAccountIsHidden() {
        let status = Status(active: "main", accounts: [], logins: [
            Login(tool: "codex", email: "", current: true, problem: "No answer"),
            Login(tool: "antigravity", email: "a@example.com", current: true, problem: "No answer, the number may be old"),
        ])
        #expect(status.otherLogins.map(\.tool) == ["antigravity"])
    }

    @Test func aNewSecretIsTriedAtOnce() async {
        let core = FakeCore()
        let store = AppStore(core: core)
        await store.refresh()
        #expect(await store.add(name: "A", kind: .token, secret: "x", created: nil) == nil)
        #expect(await eventually { core.calls.contains("test new") })
        #expect(await store.replaceSecret(of: "main", with: "x") == nil)
        #expect(await eventually { core.calls.contains("test main") })
        core.failure = CoreError("broken")
        #expect(await store.replaceSecret(of: "other", with: "x") == "broken")
        #expect(!core.calls.contains("test other"))
    }

    @Test func aSecretReplacedDuringATestIsTriedAfterIt() async {
        let core = FakeCore()
        core.testTime = .milliseconds(50)
        let store = AppStore(core: core)
        await store.refresh()
        let first = Task { await store.test("main") }
        #expect(await eventually { store.isRunning(.test("main")) })
        #expect(await store.replaceSecret(of: "main", with: "x") == nil)
        await first.value
        #expect(await eventually { core.calls.filter { $0 == "test main" }.count == 2 })
    }

    @Test func comingBackLooksAgainButNotTooOften() async {
        let core = FakeCore()
        core.current.refreshMin = 0
        let store = AppStore(core: core)
        let looks = { core.calls.filter { $0 == "refresh false" }.count }
        await store.comeBack(at: now)
        #expect(looks() == 0, "nothing is loaded yet")
        await store.refresh()
        await store.refreshQuotaIfDue(at: now)
        await store.refreshQuotaIfDue(at: now + 9000)
        #expect(looks() == 1, "without an interval only the start counts")
        await store.comeBack(at: now + 20)
        #expect(looks() == 1)
        await store.comeBack(at: now + 31)
        #expect(looks() == 2)
    }
}
