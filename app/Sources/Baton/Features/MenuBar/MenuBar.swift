import AppKit
import BatonKit
import SwiftUI

struct MenuBarLabel: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        HStack {
            Image(systemName: store.isStale ? "exclamationmark.triangle" : "gauge.with.dots.needle.50percent")
            Text(AccountText.menuTitle(store.status, now: store.now))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(store.isStale ? "Baton. Số liệu cũ. \(spoken)" : "Baton. \(spoken)")
    }

    private var spoken: String {
        if let key = store.status?.fallbackAccount(at: store.now) { return "Phiên mới đang dùng \(key.name) và tính tiền" }
        guard let account = store.status?.activeAccount else { return AccountText.noQuota }
        return "\(account.name). \(AccountText.spoken(account.quota?.live(at: store.now)))"
    }
}

struct MenuBarContent: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let problem = store.actionError ?? store.loadError {
            Text(problem)
            Divider()
        }
        if let status = store.status {
            Section("Account cho phiên mới") {
                ForEach(status.accounts) { account in
                    Toggle(title(account), isOn: Binding(
                        get: { account.id == status.active },
                        set: { _ in if account.id != status.active { choose(account) } }
                    ))
                    .disabled(store.isRunning(.use(account.id)))
                }
            }
            if let key = status.fallbackAccount(at: store.now) {
                Text("Phiên mới đang dùng \(key.name) và tính tiền")
                Button("Ngừng dùng \(key.name)") { Task { await store.stopFallback() } }
            }
            Text("Phiên đang chạy giữ account cũ")
            Divider()
            let tools = status.logins.filter { $0.tool != "claude" && $0.current }
            if !tools.isEmpty {
                Section("Công cụ khác") {
                    ForEach(tools) { login in
                        Label { Text(LoginText.summary(login, now: store.now)) } icon: { ToolIcon.menuImage(login.tool) }
                    }
                }
                Divider()
            }
        }
        Button("Cập nhật quota", systemImage: "arrow.clockwise") { Task { await store.refreshQuotaNow() } }
            .disabled(store.isRunning(.quota))
        Button("Mở Baton", systemImage: "macwindow") {
            openWindow(id: "main")
            NSApp.activate()
        }
        SettingsLink { Label("Cài đặt…", systemImage: "gearshape") }
        Divider()
        Button("Thoát Baton", systemImage: "power") { NSApp.terminate(nil) }
    }

    /// An API key keeps costing money until the user changes back, so it is confirmed first.
    private func choose(_ account: Account) {
        Task {
            if account.kind == .apiKey, !confirmsPaying(account) { return }
            await store.use(account.id)
        }
    }

    /// An alert, because the menu is closed by now and the main window may be closed too.
    private func confirmsPaying(_ account: Account) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Dùng \(account.name) cho phiên mới?"
        alert.informativeText = AccountText.paying
        // The first button is the default one, so a stray Enter never agrees.
        alert.addButton(withTitle: "Hủy")
        alert.addButton(withTitle: "Dùng và trả tiền")
        NSApp.activate()
        return alert.runModal() == .alertSecondButtonReturn
    }

    private func title(_ account: Account) -> String {
        if account.kind == .apiKey { return "\(account.name), trả tiền theo lượng dùng" }
        guard let window = account.quota?.live(at: store.now)?.fiveHour else { return "\(account.name), chưa có số liệu 5 giờ" }
        return "\(account.name), còn \(window.left)% trong 5 giờ"
    }
}
