import AppKit

/// Keeps Baton in the menu bar. The Dock icon is there only while a window is open.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Posted before the window closes. A sheet that is only taken off its window stays alive with what
    /// was typed in it, so every view that shows one closes it itself.
    static let willHide = Notification.Name("BatonWillHide")

    enum Quit { case now, toMenuBar }

    /// Stops what must not outlive the app, such as a sign-in that waits for the browser.
    var willQuit: (() -> Bool)?
    private var quitsForGood = false
    private var startedAtLogin = false
    /// Only SwiftUI can open its windows, so the menu bar item hands this over once it is there.
    private var openMain: (() -> Void)?
    /// Without this, macOS slows the timers of an app that has no window.
    private var activity: (any NSObjectProtocol)?

    /// Decided without AppKit, so that it can be tested.
    static func answer(forGood: Bool, bySystem: Bool, hasWindow: Bool) -> Quit {
        forGood || bySystem || !hasWindow ? .now : .toMenuBar
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        let center = NotificationCenter.default
        for name in [NSWindow.didBecomeMainNotification, NSWindow.willCloseNotification] {
            center.addObserver(self, selector: #selector(windowsChanged), name: name, object: nil)
        }
        center.addObserver(self, selector: #selector(letQuit), name: NSWindow.didBecomeKeyNotification, object: nil)
        center.addObserver(self, selector: #selector(letQuit), name: NSWindow.willBeginSheetNotification, object: nil)
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Tracking quota")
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
        switch Self.answer(forGood: quitsForGood, bySystem: bySystem, hasWindow: hasWindow) {
        case .now: return .terminateNow
        case .toMenuBar:
            hideToMenuBar()
            return .terminateCancel
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard willQuit?() == true else { return }
        // The child is told on another queue, which needs a moment before the process is gone.
        Thread.sleep(forTimeInterval: 0.1)
    }

    func hideToMenuBar() {
        NotificationCenter.default.post(name: Self.willHide, object: nil)
        // The question about paying asked from the menu bar panel; leaving it open counts as no.
        if NSApp.modalWindow != nil { NSApp.abortModal() }
        Task {
            // The sheets close with an animation; one that does not close is taken off.
            for _ in 0..<20 where windows.contains(where: { $0.attachedSheet != nil }) { try? await Task.sleep(for: .milliseconds(50)) }
            for window in windows {
                if let sheet = window.attachedSheet { window.endSheet(sheet) }
                window.close()
            }
            // Hidden with ⌘H, the app would keep its next window hidden too.
            if NSApp.isHidden { NSApp.unhideWithoutActivation() }
            NSApp.setActivationPolicy(.accessory)
        }
    }

    /// Opens the window at launch, except when macOS started the app at login.
    func ready(openMain: @escaping () -> Void) {
        let isFirst = self.openMain == nil
        self.openMain = openMain
        if isFirst, !startedAtLogin { showMain() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard !hasWindow, openMain != nil else { return true }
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

    private var windows: [NSWindow] { NSApp.windows.filter { $0.styleMask.contains(.titled) && !($0 is NSPanel) } }

    /// The windows of an app hidden with ⌘H are not visible, but its Dock icon says that there is one.
    private var hasWindow: Bool {
        if NSApp.isHidden { return NSApp.activationPolicy() == .regular }
        return windows.contains { $0.isVisible || $0.isMiniaturized }
    }

    /// By default an open sheet or alert refuses every request to quit, also the one of a shutdown.
    @objc private func letQuit(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        window.preventsApplicationTerminationWhenModal = false
        // The sheet is attached right after its window says that one is coming.
        Task { window.attachedSheet?.preventsApplicationTerminationWhenModal = false }
    }

    @objc private func windowsChanged() {
        // A closing window still counts as open until the next turn.
        Task { @MainActor in
            let wanted: NSApplication.ActivationPolicy = hasWindow ? .regular : .accessory
            guard NSApp.activationPolicy() != wanted else { return }
            NSApp.setActivationPolicy(wanted)
            if wanted == .regular { NSApp.activate() }
        }
    }
}
