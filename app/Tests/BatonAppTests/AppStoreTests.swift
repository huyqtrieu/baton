import BatonKit
import Foundation
import Testing

@testable import Baton

private struct Leaky: Error, LocalizedError { var errorDescription: String? { "CANARY-secret in English" } }

@MainActor
struct AppStoreTests {
    let core = FakeCore()

    @Test func loadsAndFollowsChanges() async {
        let store = AppStore(core: core)
        let following = Task { await store.follow() }
        defer { following.cancel() }
        core.emit()
        #expect(await eventually { store.status?.active == "main" })
        core.current.active = "a1"
        core.emit()
        #expect(await eventually { store.status?.active == "a1" })
    }

    @Test func failureKeepsLastGoodDataAndSaysSo() async {
        let store = AppStore(core: core)
        await store.refresh()
        #expect(!store.isStale)
        let good = store.loadedAt
        core.failure = CoreError("Không đọc được")
        await store.refresh()
        #expect(store.status?.active == "main")
        #expect(store.loadedAt == good)
        #expect(store.loadError == "Không đọc được")
        #expect(store.isStale)
        core.failure = nil
        await store.refresh()
        #expect(store.loadError == nil)
        #expect(!store.isStale)
    }

    @Test func refusesNewerData() async {
        let store = AppStore(core: core)
        core.current.version = 2
        await store.refresh()
        #expect(store.status == nil)
        #expect(store.loadError?.contains("cập nhật") == true)
    }

    @Test func anOldAnswerNeverReplacesANewerOne() async {
        let store = AppStore(core: core)
        core.manual = true
        let first = Task { await store.refresh() }
        #expect(await eventually { core.waiting.count == 1 })
        let second = Task { await store.refresh() }
        #expect(await eventually { core.waiting.count == 2 })
        var newer = core.current
        newer.active = "new"
        core.waiting[1].resume(returning: newer)
        await second.value
        core.waiting[0].resume(returning: core.current)
        await first.value
        #expect(store.status?.active == "new")
    }

    @Test func aRequestIsBusyOnlyForItsOwnControlUntilReloaded() async {
        let store = AppStore(core: core)
        await store.refresh()
        core.manual = true
        let using = Task { await store.use("a1") }
        #expect(await eventually { core.waiting.count == 1 })
        #expect(store.isRunning(.use("a1")))
        #expect(!store.isRunning(.use("a2")))
        #expect(!store.isRunning(.warning))
        await store.use("a1")
        #expect(core.calls.filter { $0 == "use a1" }.count == 1)
        core.waiting[0].resume(returning: core.current)
        #expect(await using.value)
        #expect(!store.isRunning(.use("a1")))
        #expect(store.status?.active == "a1")
    }

    @Test func failedUseShowsTheCoreSentence() async {
        let store = AppStore(core: core)
        await store.refresh()
        core.failure = CoreError("Keychain từ chối")
        #expect(await !store.use("a1"))
        #expect(store.actionError == "Keychain từ chối")
        store.dismissActionError()
        #expect(store.actionError == nil)
    }

    @Test func formErrorsGoToTheFormAndUnknownErrorsAreNotShownRaw() async {
        let store = AppStore(core: core)
        core.failure = Leaky()
        let message = await store.add(name: "A", kind: .token, secret: "CANARY", created: nil)
        #expect(message == AppStore.unknownFailure)
        #expect(store.actionError == nil)
    }

    /// A late threshold change must never turn spending back on.
    @Test func theAutomaticThresholdOnlyChangesWhileItIsOn() async {
        let store = AppStore(core: core)
        await store.refresh()
        #expect(await store.setAutoThreshold(left: 4) == nil)
        #expect(!core.calls.contains { $0.hasPrefix("auto") })
        core.current.autoSwitch = true
        await store.refresh()
        #expect(await store.setAutoThreshold(left: 4) == nil)
        #expect(core.calls.contains("auto true 4"))
    }

    @Test func turningOffWinsOverAWaitingThreshold() async {
        let store = AppStore(core: core)
        core.current.autoSwitch = true
        await store.refresh()
        core.manual = true
        let off = Task { await store.setAuto(on: false, left: nil) }
        #expect(await eventually { core.waiting.count == 1 })
        #expect(await store.setAutoThreshold(left: 4) == nil)
        core.waiting[0].resume(returning: core.current)
        _ = await off.value
        #expect(core.calls.filter { $0.hasPrefix("auto") } == ["auto false -"])
    }

    @Test func passesSettingsThrough() async {
        let store = AppStore(core: core)
        #expect(await store.setWarning(left: 20) == nil)
        #expect(await store.setAuto(on: true, left: 4) == nil)
        #expect(await store.acceptClaude("9.9.9") == nil)
        #expect(core.calls.contains("accept 9.9.9"))
        #expect(core.calls.contains("warn 20"))
        #expect(core.calls.contains("auto true 4"))
    }
}
