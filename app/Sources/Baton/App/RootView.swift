import BatonKit
import SwiftUI

enum Screen: String, CaseIterable, Identifiable {
    case accounts, sessions, projects, mcp, history

    var id: Self { self }

    var title: String {
        switch self {
        case .accounts: "Accounts"
        case .sessions: "Running sessions"
        case .projects: "Projects"
        case .mcp: "MCP profiles"
        case .history: "History"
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
                Label("Could not read the status", systemImage: "exclamationmark.triangle")
            } description: {
                Text(problem)
            } actions: {
                Button("Try again") { Task { await store.refresh() } }
            }
        } else {
            ProgressView("Reading the status…").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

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
                        Text(status.shownName(account)).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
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
            .accessibilityLabel("Using \(status.shownName(account))")
            .accessibilityValue(AccountText.spoken(quota))
        }
    }

    private func caption(_ account: Account, _ quota: Quota?) -> String {
        if store.isStale { return "Old numbers" }
        if account.kind == .apiKey { return "Pay per use" }
        if let window = quota?.fiveHour { return "\(window.left)% of 5 hours" }
        if let window = quota?.sevenDay { return "\(window.left)% of 7 days" }
        return AccountText.noQuota
    }
}

private struct Notices: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        VStack(spacing: 8) {
            if let problem = store.loadError, store.status != nil {
                NoticeBar(title: problem, detail: "These numbers were read \(TimeText().ago(store.loadedAt ?? store.now, now: store.now)) and may be old.") {
                    Button("Try again") { Task { await store.refresh() } }
                }
            }
            if store.showsShellNotice {
                NoticeBar(
                    title: "claude now goes through Baton",
                    detail: "Works in Warp, iTerm, Terminal and Orca, after you open a new tab or restart the app. Baton added a block at the end of ~/.zshrc.",
                    symbol: "checkmark.circle.fill", color: .green
                ) {
                    Button("Turn off") {
                        Task { if let problem = await store.setShell(on: false) { store.show(problem: problem) } }
                    }
                    .disabled(store.isRunning(.shell))
                    Button("Got it") { store.dismissShellNotice() }
                }
            }
            if let problem = store.actionError {
                NoticeBar(title: problem) {
                    Button("Close", systemImage: "xmark") { store.dismissActionError() }.labelStyle(.iconOnly).help("Close")
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, store.showsShellNotice || store.actionError != nil || (store.loadError != nil && store.status != nil) ? 10 : 0)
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