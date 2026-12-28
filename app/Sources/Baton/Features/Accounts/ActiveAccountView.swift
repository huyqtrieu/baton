import BatonKit
import SwiftUI

/// The account that new sessions start on.
struct ActiveAccountView<MenuItems: View>: View {
    @Environment(AppStore.self) private var store
    var account: Account
    var status: Status
    var focus: FocusState<Bool>.Binding
    var spokenFocus: AccessibilityFocusState<Bool>.Binding
    @ViewBuilder var menu: MenuItems

    var body: some View {
        let quota = account.quota?.live(at: store.now)
        HStack(alignment: .center, spacing: 28) {
            AccountMark(account: account, quota: quota, warning: status.thresholdLeft, size: 160)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Đang dùng cho phiên mới").font(.callout).foregroundStyle(.secondary)
                        Text(account.name).font(.title.bold()).lineLimit(2)
                        Text(AccountText.kind(account, in: status)).font(.callout).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityFocused(spokenFocus)
                    Spacer()
                    AccountMenu(name: account.name) { menu }.focused(focus)
                }
                numbers(quota)
                AccountProblems(account: account)
                ConnectionStatus(account: account)
                Text("Chỉ áp dụng cho phiên mới mở bằng \(Text("baton run").monospaced()). Phiên đang chạy giữ account cũ.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if status.autoSwitch, let key = status.backupAccount, account.kind != .apiKey {
                    Text("Khi 5 giờ còn \(status.autoLeft)% trở xuống, phiên mới sẽ dùng \(key.name) và tốn tiền.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 10)
    }

    @ViewBuilder private func numbers(_ quota: Quota?) -> some View {
        if let quota {
            VStack(alignment: .leading, spacing: 6) {
                line(quota.fiveHour, name: "5 giờ")
                line(quota.sevenDay, name: "7 ngày")
                HStack(spacing: 6) {
                    Text("Cập nhật \(TimeText().ago(quota.updated, now: store.now))").font(.callout).foregroundStyle(.secondary)
                    Button("Cập nhật quota ngay", systemImage: "arrow.clockwise") { Task { await store.refreshQuotaNow() } }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Cập nhật quota ngay")
                        .disabled(store.isRunning(.quota))
                }
            }
        } else if account.kind == .apiKey {
            Text("API key không có quota.")
        } else {
            Text("\(AccountText.noQuota). Mở Claude bằng account này một lần để xem quota.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func line(_ window: QuotaWindow?, name: String) -> some View {
        if let window {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(Level(left: window.left, warning: status.thresholdLeft).color).frame(width: 9, height: 9).accessibilityHidden(true)
                Text("\(window.left)%").font(.title2.weight(.semibold)).monospacedDigit()
                Text("còn trong \(name), \(TimeText().reset(window.resetDate, now: store.now))").foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            Text("Khung \(name): chưa có số liệu").foregroundStyle(.secondary)
        }
    }
}

/// Token life and the core's own error, only when there is something to say.
struct AccountProblems: View {
    var account: Account

    var body: some View {
        if let life = AccountText.life(account), life.level != .good || account.error.isEmpty {
            if life.level == .good {
                Text(life.text).font(.callout).foregroundStyle(.secondary)
            } else {
                warning(life.text, level: life.level)
            }
        }
        if !account.error.isEmpty { warning("Lỗi: \(account.error)", level: .low) }
    }

    private func warning(_ text: String, level: Level) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: level == .low ? "exclamationmark.circle.fill" : "clock.badge.exclamationmark").foregroundStyle(level.color)
        }
        .font(.callout)
    }
}

/// The connection test: a button until the account has worked once, then its latest result.
struct ConnectionStatus: View {
    @Environment(AppStore.self) private var store
    var account: Account

    var body: some View {
        if store.isRunning(.test(account.id)) {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Đang kiểm tra kết nối…").foregroundStyle(.secondary)
            }
            .font(.callout)
        } else if let check = store.checks[account.id] {
            switch check {
            case .works:
                Label { Text("Kết nối hoạt động") } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }.font(.callout)
            case .failed(let reason):
                Label { Text(reason).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }.font(.callout)
            }
        } else if !account.proven, account.error.isEmpty {
            Button("Kiểm tra kết nối") { Task { await store.test(account.id) } }
                .buttonStyle(.link)
                .font(.callout)
                .help(Self.note)
                .accessibilityLabel("Kiểm tra kết nối \(account.name)")
        }
    }

    static let note = "Gửi một câu rất ngắn qua Claude, tốn rất ít quota hoặc tiền"
}

struct AccountMenu<Items: View>: View {
    var name: String
    @ViewBuilder var items: Items

    var body: some View {
        Menu {
            items
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 24, height: 24)
                .contentShape(.rect)
                .accessibilityLabel("Thao tác với \(name)")
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Kiểm tra kết nối, đổi tên, thay token, xóa")
    }
}
