import AppKit
import SwiftUI

@main
struct BatonApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var store: AppStore

    init() {
        let store = AppStore(core: CoreFactory.make())
        _store = State(initialValue: store)
        Task { await store.follow() }
        Task { await store.keepTime() }
        Task { await store.trackQuota() }
    }

    var body: some Scene {
        SwiftUI.Window("Baton", id: "main") {
            RootView()
                .environment(store)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    Task { await store.comeBack(at: Date()) }
                }
                .environment(\.locale, Locale(identifier: "vi_VN"))
        }
        .defaultSize(width: 860, height: 640)

        Settings {
            SettingsView()
                .environment(store)
                .environment(\.locale, Locale(identifier: "vi_VN"))
        }

        MenuBarExtra {
            MenuPanel()
                .environment(store)
                .environment(\.locale, Locale(identifier: "vi_VN"))
        } label: {
            MenuBarLabel().environment(store)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Closing the window leaves the menu bar item running.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
