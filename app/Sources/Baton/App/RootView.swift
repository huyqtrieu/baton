import BatonKit
import SwiftUI

enum Screen: String, CaseIterable, Identifiable {
    case accounts, sessions, projects, mcp, history

    var id: Self { self }

    var title: String {
        switch self {
        case .accounts: "Tài khoản"
        case .sessions: "Phiên đang chạy"
        case .projects: "Project"
        case .mcp: "Profile MCP"
        case .history: "Lịch sử"
        }
    }

    var symbol: String {
        switch self {
        case .accounts: "person.crop.circle"
        case .sessions: "terminal"
        case .projects: "folder"
        case .mcp: "point.3.connected.trianglepath.dotted"
        case .history: "clock"
        }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openSettings) private var openSettings
    @AppStorage("screen") private var screen = Screen.accounts

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { screen }, set: { if let new = $0 { screen = new } })) {
                ForEach(Screen.allCases) { item in
                    Label(item.title, systemImage: item.symbol)
                        .badge(item == .sessions ? store.status?.sessions.count ?? 0 : 0)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
            .safeAreaInset(edge: .bottom) { ActiveSummary { screen = .accounts } }
        } detail: {
            content
                .navigationTitle(screen.title)
                .safeAreaInset(edge: .top, spacing: 0) { Notices() }
        }
        .frame(minWidth: 680, minHeight: 440)
        .onAppear { if PreviewOptions.opensSettings { openSettings() } }
    }

    @ViewBuilder private var content: some View {
        if let status = store.status {
            switch screen {
            case .accounts: AccountsView(status: status)
            case .sessions: SessionsView(status: status)
            case .projects: ProjectsView(mcp: status.mcp) { screen = .mcp }
            case .mcp: ProfilesView(mcp: status.mcp)
            case .history: HistoryView(status: status)
            }
        } else if let problem = store.loadError {
            ContentUnavailableView {
                Label("Chưa đọc được trạng thái", systemImage: "exclamationmark.triangle")
            } description: {
                Text(problem)
            } actions: {
                Button("Thử lại") { Task { await store.refresh() } }
            }
        } else {
            ProgressView("Đang đọc trạng thái…").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// The active account at the foot of the sidebar.
private struct ActiveSummary: View {
    @Environment(AppStore.self) private var store
    var open: () -> Void

    var body: some View {
        if let status = store.status, let account = status.activeAccount {
            let quota = account.quota?.live(at: store.now)
            Button(action: open) {
                HStack(spacing: 10) {
                    AccountMark(account: account, quota: quota, warning: status.thresholdLeft, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(account.name).fontWeight(.medium).lineLimit(1)
                        Text(caption(account, quota)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(12)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Đang dùng \(account.name)")
            .accessibilityValue(AccountText.spoken(quota))
        }
    }

    private func caption(_ account: Account, _ quota: Quota?) -> String {
        if store.isStale { return "Số liệu cũ" }
        if account.kind == .apiKey { return "Trả tiền theo lượng dùng" }
        if let window = quota?.fiveHour { return "Còn \(window.left)% trong 5 giờ" }
        if let window = quota?.sevenDay { return "Còn \(window.left)% trong 7 ngày" }
        return AccountText.noQuota
    }
}

/// Failures, shown above every screen.
private struct Notices: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        VStack(spacing: 8) {
            if let problem = store.loadError, store.status != nil {
                NoticeBar(title: problem, detail: "Đang hiện số liệu đọc \(TimeText().ago(store.loadedAt ?? store.now, now: store.now)), có thể đã cũ.") {
                    Button("Thử lại") { Task { await store.refresh() } }
                }
            }
            if store.hasSetUpShell {
                NoticeBar(
                    title: "Lệnh claude giờ đi qua Baton",
                    detail: "Áp dụng cho Warp, iTerm, Terminal và Orca, sau khi mở tab hoặc app mới. Baton đã thêm một đoạn vào cuối ~/.zshrc.",
                    symbol: "checkmark.circle.fill", color: .green
                ) {
                    Button("Tắt") {
                        store.dismissShellNotice()
                        Task { await store.setShell(on: false) }
                    }
                    Button("Đã hiểu") { store.dismissShellNotice() }
                }
            }
            if let problem = store.actionError {
                NoticeBar(title: problem) {
                    Button("Đóng", systemImage: "xmark") { store.dismissActionError() }.labelStyle(.iconOnly).help("Đóng")
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, store.hasSetUpShell || store.actionError != nil || (store.loadError != nil && store.status != nil) ? 10 : 0)
    }
}

struct NoticeBar<Actions: View>: View {
    var title: String
    var detail: String?
    var symbol = "exclamationmark.triangle.fill"
    var color = Color.red
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(color).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                if let detail { Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            actions
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(color.opacity(0.35)) }
    }
}
