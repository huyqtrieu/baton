import BatonKit
import SwiftUI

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
                        Text("In use for new sessions").font(.callout).foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            ToolIcon(tool: "claude", size: 30)
                            Text(account.name).font(.title.bold()).lineLimit(2)
                        }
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
                Text("Only applies to sessions you open from now on. Running sessions keep their account.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if status.autoSwitch, let key = status.backupAccount, account.kind != .apiKey {
                    Text("When the 5-hour window has \(status.autoLeft)% left or less, new sessions will use \(key.name) and cost money.")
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
                line(quota.fiveHour, name: "5-hour window")
                line(quota.sevenDay, name: "7-day window")
                Text("Updated \(TimeText().ago(quota.updated, now: store.now))").font(.callout).foregroundStyle(.secondary)
            }
        } else if account.kind == .apiKey {
            Text("An API key has no quota.")
        } else {
            Text("\(AccountText.noQuota). Open Claude with this account once to see it.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func line(_ window: QuotaWindow?, name: String) -> some View {
        if let window {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(Level(left: window.left, warning: status.thresholdLeft).color).frame(width: 9, height: 9).accessibilityHidden(true)
                Text("\(window.left)%").font(.title2.weight(.semibold)).monospacedDigit()
                Text("left in the \(name), \(TimeText().reset(window.resetDate, now: store.now))").foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            Text("\(name): no data yet").foregroundStyle(.secondary)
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
        if !account.error.isEmpty { warning("Error: \(account.error)", level: .low) }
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
                Text("Testing the connection…").foregroundStyle(.secondary)
            }
            .font(.callout)
        } else if let check = store.checks[account.id] {
            switch check {
            case .works:
                Label { Text("The connection works") } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }.font(.callout)
            case .failed(let reason):
                Label { Text(reason).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }.font(.callout)
            }
        } else if !account.proven, account.error.isEmpty {
            Button("Test connection") { Task { await store.test(account.id) } }
                .buttonStyle(.link)
                .font(.callout)
                .help(Self.note)
                .accessibilityLabel("Test the connection of \(account.name)")
        }
    }

    static let note = "Sends one very short question to Claude, which uses very little quota or money"
}

struct AccountMenu<Items: View>: View {
    var name: String
    var help = "Test connection, rename, replace token, delete"
    @ViewBuilder var items: Items

    var body: some View {
        Menu {
            items
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 24, height: 24)
                .contentShape(.rect)
                .accessibilityLabel("Actions for \(name)")
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(help)
    }
}
