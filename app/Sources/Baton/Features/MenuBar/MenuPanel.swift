import AppKit
import BatonKit
import SwiftUI

/// What opens under the menu bar item: the active account, the ones to change to, and the other tools.
struct MenuPanel: View {
    @Environment(AppStore.self) private var store
    var quit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            notices
            if let status = store.status {
                if let account = status.activeAccount {
                    ActivePanel(account: account, status: status).padding(16)
                }
                let others = status.accounts.filter { $0.id != status.active }
                if !others.isEmpty {
                    PanelSection(title: "Đổi cho phiên mới") { OtherAccounts(accounts: others, status: status) }
                }
                let tools = status.otherLogins.filter(\.current)
                if !tools.isEmpty {
                    PanelSection(title: "Công cụ khác") {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(tools) { ToolPanel(login: $0, warning: status.thresholdLeft) }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 14)
                    }
                }
            } else if store.loadError == nil {
                ProgressView("Đang đọc trạng thái…").frame(maxWidth: .infinity).padding(32)
            }
            Divider()
            PanelFooter(quit: quit)
        }
        .frame(width: 340)
    }

    @ViewBuilder private var notices: some View {
        let key = store.status?.fallbackAccount(at: store.now)
        if let problem = store.actionError ?? store.loadError {
            notice(problem, symbol: "exclamationmark.triangle.fill", color: .red) {
                if store.actionError != nil {
                    Button("Đóng", systemImage: "xmark") { store.dismissActionError() }.labelStyle(.iconOnly).buttonStyle(.borderless)
                } else {
                    Button("Thử lại") { Task { await store.refresh() } }
                }
            }
        }
        if let key {
            notice("Phiên mới đang dùng \(key.name) và tính tiền", symbol: "creditcard.fill", color: .orange) {
                Button("Ngừng dùng") { Task { await store.stopFallback() } }.disabled(store.isRunning(.stop))
            }
        }
    }

    private func notice(_ text: String, symbol: String, color: Color, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(color).accessibilityHidden(true)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            action().controlSize(.small)
        }
        .padding(10)
        .background(color.opacity(0.14), in: .rect(cornerRadius: 10))
        .padding([.horizontal, .top], 12)
    }
}

private struct PanelSection<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        Divider().padding(.horizontal, 16)
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
        content
    }
}

private struct ActivePanel: View {
    @Environment(AppStore.self) private var store
    var account: Account
    var status: Status

    var body: some View {
        let quota = account.quota?.live(at: store.now)
        HStack(spacing: 16) {
            AccountMark(account: account, quota: quota, warning: status.thresholdLeft, size: 88)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(account.name).font(.title3.weight(.semibold)).lineLimit(1)
                    Text(caption).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(caption)
                }
                if account.kind == .apiKey {
                    Text("Trả tiền theo lượng dùng").font(.callout)
                } else if quota == nil {
                    Text(AccountText.noQuota).font(.callout)
                } else {
                    Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 3) {
                        line(quota?.fiveHour, name: "5 giờ")
                        line(quota?.sevenDay, name: "7 ngày")
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var caption: String {
        account.kind == .login && !status.mainEmail.isEmpty ? status.mainEmail : AccountText.kind(account, in: status)
    }

    private func line(_ window: QuotaWindow?, name: String) -> some View {
        GridRow(alignment: .firstTextBaseline) {
            Text(window.map { "\($0.left)%" } ?? "--")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(window.map { $0.left <= status.thresholdLeft } == true ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                .gridColumnAlignment(.trailing)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(.callout)
                if let window {
                    Text(TimeText().reset(window.resetDate, now: store.now)).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct OtherAccounts: View {
    @Environment(AppStore.self) private var store
    var accounts: [Account]
    var status: Status

    private static let rowHeight: CGFloat = 44
    private static let mostRows = 5

    var body: some View {
        Group {
            if accounts.count > Self.mostRows {
                // Half a row more, so that it shows there is something to scroll to.
                ScrollView { rows }.frame(height: Self.rowHeight * (CGFloat(Self.mostRows) + 0.5))
            } else {
                rows
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(accounts) { account in
                Button { choose(account) } label: { row(account) }
                    .buttonStyle(PanelRowStyle())
                    .disabled(store.isRunning(.use(account.id)))
                    .help("Dùng \(account.name) cho phiên mới")
                    .accessibilityLabel("Dùng \(account.name)")
                    .accessibilityValue(account.kind == .apiKey ? "Trả tiền theo lượng dùng" : AccountText.spoken(account.quota?.live(at: store.now)))
            }
        }
    }

    private func row(_ account: Account) -> some View {
        let quota = account.quota?.live(at: store.now)
        return HStack(spacing: 10) {
            AccountMark(account: account, quota: quota, warning: status.thresholdLeft, size: 30)
            Text(account.name).lineLimit(1)
            Spacer(minLength: 8)
            if store.isRunning(.use(account.id)) {
                ProgressView().controlSize(.small)
            } else {
                Text(AccountText.brief(account, quota: quota))
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(AccountText.isBroken(account) ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
        }
        .frame(height: Self.rowHeight)
    }

    /// An API key keeps costing money until the user changes back, so it is confirmed first.
    private func choose(_ account: Account) {
        if account.kind == .apiKey, !confirmsPaying(account) { return }
        Task { await store.use(account.id) }
    }

    /// An alert, because the panel closes as soon as something else is in front.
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
}

private struct PanelRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        @State private var hovers = false
        var configuration: Configuration

        var body: some View {
            configuration.label
                .padding(.horizontal, 8)
                .background(.primary.opacity(configuration.isPressed ? 0.16 : hovers ? 0.09 : 0), in: .rect(cornerRadius: 9))
                .contentShape(.rect)
                .onHover { hovers = $0 }
        }
    }
}

private struct ToolPanel: View {
    @Environment(AppStore.self) private var store
    var login: Login
    var warning: Int

    var body: some View {
        let groups = login.groups(at: store.now)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ToolIcon(tool: login.tool, size: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text(LoginText.tool(login))
                    if let note = note(groups.isEmpty) {
                        Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if !groups.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 8) {
                    ForEach(groups, id: \.name) { group in
                        HStack(spacing: 8) {
                            LimitRing(limits: group.limits, warning: warning, size: 36)
                            VStack(alignment: .leading, spacing: 0) {
                                if !group.name.isEmpty { Text(group.name).font(.caption).foregroundStyle(.secondary) }
                                ForEach(Array(group.limits.enumerated()), id: \.offset) { line($0.element) }
                            }
                        }
                    }
                }
                .padding(.leading, 40)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func note(_ empty: Bool) -> String? {
        if !login.problem.isEmpty { return login.problem }
        if empty { return AccountText.noQuota }
        return login.email.isEmpty ? nil : login.email
    }

    private func line(_ limit: Limit) -> some View {
        let color: AnyShapeStyle = limit.left <= warning ? AnyShapeStyle(.red) : AnyShapeStyle(.primary)
        return Text("\(Text("\(limit.left)%").fontWeight(.semibold).foregroundStyle(color)) \(LoginText.span(limit.minutes))")
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .accessibilityLabel("Còn \(limit.left)% trong \(LoginText.span(limit.minutes))")
    }
}

private struct PanelFooter: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    var quit: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button { Task { await store.refreshQuotaNow() } } label: {
                HStack(spacing: 6) {
                    if store.isRunning(.quota) {
                        ProgressView().controlSize(.small)
                        Text("Đang cập nhật…")
                    } else {
                        Image(systemName: "arrow.clockwise")
                        Text(age)
                    }
                }
                .font(.callout)
                .frame(height: 28)
            }
            .disabled(store.isRunning(.quota))
            .keyboardShortcut("r")
            .help("Cập nhật quota của mọi công cụ (⌘R)")
            .accessibilityLabel("Cập nhật quota")
            Spacer()
            icon("Mở Baton", "macwindow", key: "o") {
                openWindow(id: "main")
                NSApp.activate()
            }
            icon("Cài đặt", "gearshape", key: ",") {
                openSettings()
                NSApp.activate()
            }
            icon("Thoát hẳn Baton (⌥⌘Q)", "power", key: "q", modifiers: [.command, .option], action: quit)
        }
        .buttonStyle(PanelRowStyle())
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private var age: String {
        guard let updated = store.status?.activeAccount?.quota?.updated else { return "Cập nhật" }
        return "Cập nhật \(TimeText().ago(updated, now: store.now))"
    }

    private func icon(_ title: String, _ symbol: String, key: KeyEquivalent, modifiers: EventModifiers = .command, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 16, height: 28) }
            .keyboardShortcut(key, modifiers: modifiers)
            .help(title)
            .accessibilityLabel(title)
    }
}
