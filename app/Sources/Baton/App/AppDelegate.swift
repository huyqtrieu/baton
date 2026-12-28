import AppKit

/// Keeps Baton in the menu bar. The Dock icon is there only while a window is open.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// How the app starts and quits, without AppKit so that it can be tested.
    enum Quit { case now, toMenuBar }

    private var quitsForGood = false
    private var startedAtLogin = false
    /// Only SwiftUI can open its windows, so the menu bar item hands this over once it is there.
    private var openMain: (() -> Void)?
    /// Without this, macOS slows the timers of an app that has no window.
    private var activity: (any NSObjectProtocol)?

    static func answer(forGood: Bool, bySystem: Bool, hasWindow: Bool) -> Quit {
        forGood || bySystem || !hasWindow ? .now : .toMenuBar
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        let center = NotificationCenter.default
        for name in [NSWindow.didBecomeMainNotification, NSWindow.willCloseNotification] {
            center.addObserver(self, selector: #selector(windowsChanged), name: name, object: nil)
        }
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Theo dõi quota")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        startedAtLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Quitting with a window open only closes the window. Logging out and shutting down are never held up.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let bySystem = event?.eventID == kAEQuitApplication && event?.attributeDescriptor(forKeyword: kAEQuitReason) != nil
        switch Self.answer(forGood: quitsForGood, bySystem: bySystem, hasWindow: !openWindows.isEmpty) {
        case .now: return .terminateNow
        case .toMenuBar:
            for window in openWindows {
                if let sheet = window.attachedSheet { window.endSheet(sheet) }
                window.close()
            }
            return .terminateCancel
        }
    }

    /// Opens the window at launch, except when macOS started the app at login.
    func ready(openMain: @escaping () -> Void) {
        self.openMain = openMain
        if !startedAtLogin { showMain() }
    }

    /// The app was opened again from the Finder, Spotlight or the Dock.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard openWindows.isEmpty, openMain != nil else { return true }
        showMain()
        return false
    }

    /// The Dock icon first: a window of an app without one can open behind the others.
    private func showMain() {
        NSApp.setActivationPolicy(.regular)
        openMain?()
        NSApp.activate()
    }

    func quitForGood() {
        quitsForGood = true
        NSApp.terminate(nil)
    }

    private var openWindows: [NSWindow] {
        NSApp.windows.filter { $0.styleMask.contains(.titled) && !($0 is NSPanel) && ($0.isVisible || $0.isMiniaturized) }
    }

    @objc private func windowsChanged() {
        // A closing window still counts as open until the next turn.
        Task { @MainActor in
            let wanted: NSApplication.ActivationPolicy = openWindows.isEmpty ? .accessory : .regular
            guard NSApp.activationPolicy() != wanted else { return }
            NSApp.setActivationPolicy(wanted)
            if wanted == .regular { NSApp.activate() }
        }
    }
}
