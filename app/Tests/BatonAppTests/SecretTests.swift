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
        #expect(SecretText.problem("sk-ant-api03-CANARYabcdefghijk", kind: .token) == "Đây là API key. Hãy chọn loại API key.")
        #expect(SecretText.problem("sk-ant-oat01-CANARYabcdefghijk", kind: .apiKey) == "Đây là token dài hạn. Hãy chọn loại Token dài hạn.")
        #expect(SecretText.problem("CANARY", kind: .token) == "Token phải bắt đầu bằng sk-ant-oat.")
        #expect(SecretText.problem("CANARY", kind: .apiKey) == "API key phải bắt đầu bằng sk-ant-api.")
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
        core.failure = CoreError("Không dùng được Account chính: đăng nhập bị từ chối")
        await store.test("main")
        #expect(store.checks["main"] == .failed("Không dùng được Account chính: đăng nhập bị từ chối"))
        #expect(store.actionError == nil)
    }

    @Test func aNewSecretForgetsTheOldResult() async {
        let store = AppStore(core: core)
        await store.test("main")
        _ = await store.replaceSecret(of: "main", with: "x")
        #expect(store.checks["main"] == nil)
    }
}
