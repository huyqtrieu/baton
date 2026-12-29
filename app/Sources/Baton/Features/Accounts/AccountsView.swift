import BatonKit
import SwiftUI

struct AccountsView: View {
    @Environment(AppStore.self) private var store
    var status: Status

    @State private var sheet: AccountSheet? = PreviewOptions.sheet
    @State private var removing: Account?
    @State private var paying: Account?
    /// The warnings the user has put off, each for one account, window and reset.
    @State private var hushed: Set<String> = []
    @FocusState private var activeFocused: Bool
    @AccessibilityFocusState private var activeSpoken: Bool

    private var others: [Account] { status.accounts.filter { $0.id != status.active } }

    var body: some View {
        Form {
            if let account = status.activeAccount {
                fallback()
                lowQuota(account)
                Section {
                    ActiveAccountView(account: account, status: status, focus: $activeFocused, spokenFocus: $activeSpoken) { menu(account) }
                }
            }
            Section {
                if others.isEmpty {
                    LabeledContent("Add a long-lived token or an API key to switch when you need to.") {
                        Button("Add account…") { sheet = .add }
                    }
                }
                ForEach(others) { account in
                    AccountRow(account: account, status: status, use: { choose(account) }) { menu(account) }
                        .contextMenu { menu(account) }
                }
            } header: {
                Text("Other Claude accounts")
            } footer: {
                Text("The outer ring is the 5-hour window, the inner ring is the 7-day window. Both show what is left. An account that is not running shows the numbers of its last use.")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ToolsSection(status: status)
        }
        .formStyle(.grouped)
        .toolbar {
            Button { Task { await store.refreshQuotaNow() } } label: {
                if store.isRunning(.quota) {
                    ProgressView().controlSize(.small).accessibilityLabel("Updating quota")
                } else {
                    Label("Update quota", systemImage: "arrow.clockwise")
                }
            }
            .help("Update the quota of all tools (⌘R)")
            .keyboardShortcut("r")
            .disabled(store.isRunning(.quota))
            Button("Add account", systemImage: "plus") { sheet = .add }
                .help("Add account (⌘N)")
                .keyboardShortcut("n")
        }
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.willHide)) { _ in
            sheet = nil
            paying = nil
            removing = nil
        }
        .sheet(item: $sheet) { AccountSheetView(sheet: $0) }
        .confirmationDialog(
            "Use \(paying?.name ?? "API key") for new sessions?",
            isPresented: Binding(get: { paying != nil }, set: { if !$0 { paying = nil } }),
            presenting: paying
        ) { account in
            Button("Use and pay") { use(account) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text(AccountText.paying)
        }
        .confirmationDialog(
            "Delete \(removing?.name ?? "account")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { account in
            Button("Delete account", role: .destructive) { remove(account) }
            Button("Cancel", role: .cancel) {}
        } message: { account in
            Text(account.id == status.backupKey
                ? "The token or key is also deleted from the Keychain. This is the backup API key, so automatic use of the API key turns off."
                : "The token or key is also deleted from the Keychain. This cannot be undone.")
        }
    }

    @ViewBuilder private func lowQuota(_ account: Account) -> some View {
        let low = (account.quota?.live(at: store.now)?.lowWindows(warning: status.thresholdLeft) ?? [])
            .filter { !hushed.contains(warningKey(account, $0.name, $0.window)) }
        if !low.isEmpty {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.title2).foregroundStyle(.red).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(status.shownName(account)) is almost out of quota").fontWeight(.semibold)
                        ForEach(low, id: \.name) { item in
                            Text("\(item.window.left)% left in the \(item.name), \(TimeText().reset(item.window.resetDate, now: store.now)).")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Spacer()
                    Button("Later") { hushed.formUnion(low.map { warningKey(account, $0.name, $0.window) }) }
                    if let key = status.backupAccount {
                        Button("Use API key…") { choose(key) }
                            .disabled(store.isRunning(.use(key.id)))
                            .help("New sessions will cost money for what they use")
                    }
                }
            }
        }
    }

    private func warningKey(_ account: Account, _ name: String, _ window: QuotaWindow) -> String {
        "\(account.id) \(name) \(window.resetsAt)"
    }

    @ViewBuilder private func menu(_ account: Account) -> some View {
        Button("Test connection", systemImage: "bolt.horizontal") { Task { await store.test(account.id) } }
            .disabled(store.isRunning(.test(account.id)))
            .help(ConnectionStatus.note)
        Button("Rename…", systemImage: "pencil") { sheet = .rename(account) }
        if account.hasSecret {
            Button(account.kind == .apiKey ? "Replace API key…" : "Replace token…", systemImage: "arrow.triangle.2.circlepath") { sheet = .replace(account) }
            Divider()
            let block = status.removalBlock(account)
            Button("Delete…", systemImage: "trash", role: .destructive) { removing = account }
                .disabled(block != nil || store.isRunning(.remove(account.id)))
            if let block { Text(block) }
        }
    }

    /// New sessions cost money although another account is shown as active, so this comes first.
    @ViewBuilder private func fallback() -> some View {
        if let key = status.fallbackAccount(at: store.now), let until = status.fallback?.until {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "creditcard.fill").font(.title2).foregroundStyle(.orange).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("New sessions use \(key.name) and cost money").fontWeight(.semibold)
                        Text("Until the quota \(TimeText().reset(Date(timeIntervalSince1970: Double(until)), now: store.now)).")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer()
                    Button("Stop using it") { Task { await store.stopFallback() } }.disabled(store.isRunning(.stop))
                }
            }
        }
    }

    /// An API key keeps costing money until the user changes back, so it is confirmed first.
    private func choose(_ account: Account) {
        if account.kind == .apiKey { paying = account } else { use(account) }
    }

    private func use(_ account: Account) {
        Task {
            guard await store.use(account.id) else { return }
            AccessibilityNotification.Announcement("Using \(account.name) for new sessions").post()
            focusActive()
        }
    }

    private func remove(_ account: Account) {
        Task { if await store.remove(account.id) { focusActive() } }
    }

    /// The row that had the focus is gone, so the focus goes to the active account.
    private func focusActive() {
        activeFocused = true
        activeSpoken = true
    }
}
