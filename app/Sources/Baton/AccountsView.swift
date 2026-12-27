import BatonKit
import SwiftUI

struct AccountsView: View {
    @Environment(AppStore.self) private var store
    var status: Status

    @State private var sheet: AccountSheet? = PreviewOptions.sheet
    @State private var removing: Account?
    /// The resets the user has already been warned about and put off.
    @State private var hushed: Set<Int64> = []
    @FocusState private var activeFocused: Bool
    @AccessibilityFocusState private var activeSpoken: Bool

    private var others: [Account] { status.accounts.filter { $0.id != status.active } }

    var body: some View {
        Form {
            if let account = status.activeAccount {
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
                    AccountRow(account: account, status: status, use: { use(account) }) { menu(account) }
                        .contextMenu { menu(account) }
                }
            } header: {
                Text("Account khác")
            } footer: {
                Text("Vòng ngoài là quota 5 giờ, vòng trong là 7 ngày, đều là phần còn lại. Account không chạy thì hiện số của lần dùng gần nhất.")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .toolbar {
            Button("Thêm account", systemImage: "plus") { sheet = .add }
                .help("Thêm account (⌘N)")
                .keyboardShortcut("n")
        }
        .sheet(item: $sheet) { AccountSheetView(sheet: $0) }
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
            .filter { !hushed.contains($0.window.resetsAt) }
        if !low.isEmpty {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.title2).foregroundStyle(.red).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(account.name) sắp hết quota").fontWeight(.semibold)
                        ForEach(low, id: \.name) { item in
                            Text("Còn \(item.window.left)% trong \(item.name), \(TimeText().reset(item.window.resetDate, now: store.now)).")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Spacer()
                    Button("Để sau") { hushed.formUnion(low.map(\.window.resetsAt)) }
                    if let key = status.backupAccount {
                        Button("Dùng API key") { use(key) }
                            .disabled(store.isRunning(.use(key.id)))
                            .help("Phiên mới sẽ trả tiền theo lượng dùng")
                    }
                }
            }
        }
    }

    @ViewBuilder private func menu(_ account: Account) -> some View {
        Button("Kiểm tra kết nối") { Task { await store.test(account.id) } }
            .disabled(store.isRunning(.test(account.id)))
            .help(ConnectionStatus.note)
        Button("Đổi tên…") { sheet = .rename(account) }
        if account.hasSecret {
            Button(account.kind == .apiKey ? "Thay API key…" : "Thay token…") { sheet = .replace(account) }
            Divider()
            let block = status.removalBlock(account)
            Button("Xóa…", role: .destructive) { removing = account }
                .disabled(block != nil || store.isRunning(.remove(account.id)))
            if let block { Text(block) }
        }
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
