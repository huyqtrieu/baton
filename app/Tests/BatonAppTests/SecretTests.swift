import BatonKit
import Foundation
import Testing

@testable import Baton

struct SecretTests {
    @Test func showsOnlyTheEnds() {
        let shown = SecretText.masked("sk-ant-oat01-CANARYabcdefghijk7Qx")
        #expect(shown == "sk-ant-oat01-••••••••7Qx")
        #expect(!shown.contains("CANARY"))
        #expect(SecretText.masked("  sk-ant-api03-CANARYabcdefghijk9fK\n") == "sk-ant-api03-••••••••9fK")
    }

    @Test func showsNothingOfAnythingElse() {
        // A password pasted by mistake must not appear at all.
        #expect(SecretText.masked("my-password-CANARY") == "••••••••")
        #expect(SecretText.masked("sk-ant-oat01-ab") == "••••••••")
        #expect(SecretText.masked("") == "")
    }

    @Test func saysWhenThePastedTextIsTheWrongKind() {
        #expect(SecretText.problem("sk-ant-oat01-CANARYabcdefghijk7Qx", kind: .token) == nil)
        #expect(SecretText.problem("", kind: .token) == nil)
        #expect(SecretText.problem("sk-ant-api03-CANARYabcdefghijk", kind: .token) == "This is an API key. Choose the type API key.")
        #expect(SecretText.problem("sk-ant-oat01-CANARYabcdefghijk", kind: .apiKey) == "This is a long-lived token. Choose the type Long-lived token.")
        #expect(SecretText.problem("CANARY", kind: .token) == "A token must start with sk-ant-oat.")
        #expect(SecretText.problem("CANARY", kind: .apiKey) == "An API key must start with sk-ant-api.")
    }
}

struct FallbackTests {
    private let key = Account(id: "k", name: "API", kind: .apiKey)
    private let main = Account(id: "main", name: "Main", kind: .login)

    @Test func theKeyInUseIsNamedOnlyUntilTheReset() {
        let status = Status(active: "main", autoSwitch: true, fallback: Fallback(to: "k", until: 100), accounts: [main, key])
        #expect(status.fallbackAccount(at: Date(timeIntervalSince1970: 99))?.name == "API")
        #expect(status.fallbackAccount(at: Date(timeIntervalSince1970: 100)) == nil)
        #expect(Status(active: "main", accounts: [main, key]).fallbackAccount(at: Date()) == nil)
    }

    @Test func theMenuBarSaysWhenNewSessionsCostMoney() {
        let status = Status(active: "main", autoSwitch: true, fallback: Fallback(to: "k", until: 100), accounts: [main, key])
        #expect(AccountText.menuTitle(status, now: Date(timeIntervalSince1970: 50)) == "API")
    }
}

@MainActor
struct ConnectionTests {
    let core = FakeCore()

    @Test func remembersWhatTheTestShowed() async {
        let store = AppStore(core: core)
        await store.test("main")
        #expect(core.calls.contains("test main"))
        #expect(store.checks["main"] == .works)
        core.failure = CoreError("Main account does not work: sign-in refused")
        await store.test("main")
        #expect(store.checks["main"] == .failed("Main account does not work: sign-in refused"))
        #expect(store.actionError == nil)
    }

    @Test func aNewSecretForgetsTheOldResult() async {
        let store = AppStore(core: core)
        await store.test("main")
        _ = await store.replaceSecret(of: "main", with: "x")
        #expect(store.checks["main"] == nil)
    }
}
