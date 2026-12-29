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
        if !CoreFactory.isPreview { Task { await store.setUpShell(remembering: .standard) } }
    }

    var body: some Scene {
        SwiftUI.Window("Baton", id: "main") {
            RootView()
                .environment(store)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    Task { await store.comeBack(at: Date()) }
                }
                .environment(\.locale, Locale(identifier: "en_US"))
        }
        .defaultSize(width: 960, height: 660)
        // The menu bar item opens it, except when macOS started the app at login.
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .appTermination) {
                Button("Close Baton, keep it in the menu bar") { delegate.hideToMenuBar() }.keyboardShortcut("q")
                Button("Quit Baton completely") { delegate.quitForGood() }.keyboardShortcut("q", modifiers: [.command, .option])
            }
        }

        Settings {
            SettingsView(quit: delegate.quitForGood)
                .environment(store)
                .environment(\.locale, Locale(identifier: "en_US"))
        }

        MenuBarExtra {
            MenuPanel(quit: delegate.quitForGood)
                .environment(store)
                .environment(\.locale, Locale(identifier: "en_US"))
        } label: {
            MenuBarLabel(ready: delegate.ready).environment(store)
                .onAppear { delegate.willQuit = store.cancelSignIn }
        }
        .menuBarExtraStyle(.window)
    }
}
