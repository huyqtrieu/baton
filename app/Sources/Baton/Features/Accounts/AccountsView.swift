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
                    LabeledContent("Thêm token dài hạn hoặc API key để đổi qua lại khi cần.") {
                        Button("Thêm account…") { sheet = .add }
                    }
                }
                ForEach(others) { account in
                    AccountRow(account: account, status: status, use: { choose(account) }) { menu(account) }
                        .contextMenu { menu(account) }
                }
            } header: {
                Text("Account Claude khác")
            } footer: {
                Text("Vòng ngoài là quota 5 giờ, vòng trong là 7 ngày, đều là phần còn lại. Account không chạy thì hiện số của lần dùng gần nhất.")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ToolsSection(status: status)
        }
        .formStyle(.grouped)
        .toolbar {
            Button { Task { await store.refreshQuotaNow() } } label: {
                if store.isRunning(.quota) {
                    ProgressView().controlSize(.small).accessibilityLabel("Đang cập nhật quota")
                } else {
                    Label("Cập nhật quota", systemImage: "arrow.clockwise")
                }
            }
            .help("Cập nhật quota của mọi công cụ (⌘R)")
            .keyboardShortcut("r")
            .disabled(store.isRunning(.quota))
            Button("Thêm account", systemImage: "plus") { sheet = .add }
                .help("Thêm account (⌘N)")
                .keyboardShortcut("n")
        }
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.willHide)) { _ in
            sheet = nil
            paying = nil
            removing = nil
        }
        .sheet(item: $sheet) { AccountSheetView(sheet: $0) }
        .confirmationDialog(
            "Dùng \(paying?.name ?? "API key") cho phiên mới?",
            isPresented: Binding(get: { paying != nil }, set: { if !$0 { paying = nil } }),
            presenting: paying
        ) { account in
            Button("Dùng và trả tiền") { use(account) }
            Button("Hủy", role: .cancel) {}
        } message: { _ in
            Text(AccountText.paying)
        }
        .confirmationDialog(
            "Xóa \(removing?.name ?? "account")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { account in
            Button("Xóa account", role: .destructive) { remove(account) }
            Button("Hủy", role: .cancel) {}
        } message: { account in
            Text(account.id == status.backupKey
                ? "Token hoặc key cũng bị xóa khỏi Keychain. Đây là API key dự phòng, nên phần tự dùng API key sẽ tắt."
                : "Token hoặc key cũng bị xóa khỏi Keychain. Không hoàn tác được.")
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
                        Text("\(status.shownName(account)) sắp hết quota").fontWeight(.semibold)
                        ForEach(low, id: \.name) { item in
                            Text("Còn \(item.window.left)% trong \(item.name), \(TimeText().reset(item.window.resetDate, now: store.now)).")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Spacer()
                    Button("Để sau") { hushed.formUnion(low.map { warningKey(account, $0.name, $0.window) }) }
                    if let key = status.backupAccount {
                        Button("Dùng API key…") { choose(key) }
                            .disabled(store.isRunning(.use(key.id)))
                            .help("Phiên mới sẽ trả tiền theo lượng dùng")
                    }
                }
            }
        }
    }

    private func warningKey(_ account: Account, _ name: String, _ window: QuotaWindow) -> String {
        "\(account.id) \(name) \(window.resetsAt)"
    }

    @ViewBuilder private func menu(_ account: Account) -> some View {
        Button("Kiểm tra kết nối", systemImage: "bolt.horizontal") { Task { await store.test(account.id) } }
            .disabled(store.isRunning(.test(account.id)))
            .help(ConnectionStatus.note)
        Button("Đổi tên…", systemImage: "pencil") { sheet = .rename(account) }
        if account.hasSecret {
            Button(account.kind == .apiKey ? "Thay API key…" : "Thay token…", systemImage: "arrow.triangle.2.circlepath") { sheet = .replace(account) }
            Divider()
            let block = status.removalBlock(account)
            Button("Xóa…", systemImage: "trash", role: .destructive) { removing = account }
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
                        Text("Phiên mới đang dùng \(key.name) và tính tiền").fontWeight(.semibold)
                        Text("Đến khi quota \(TimeText().reset(Date(timeIntervalSince1970: Double(until)), now: store.now)).")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer()
                    Button("Ngừng dùng") { Task { await store.stopFallback() } }.disabled(store.isRunning(.stop))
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
            AccessibilityNotification.Announcement("Đang dùng \(account.name) cho phiên mới").post()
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
