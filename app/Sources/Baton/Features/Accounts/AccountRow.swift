import BatonKit
import SwiftUI

struct AccountRow<MenuItems: View>: View {
    @Environment(AppStore.self) private var store
    var account: Account
    var status: Status
    var use: () -> Void
    @ViewBuilder var menu: MenuItems

    var body: some View {
        let quota = account.quota?.live(at: store.now)
        HStack(spacing: 14) {
            AccountMark(account: account, quota: quota, warning: status.thresholdLeft, size: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name).fontWeight(.semibold)
                Text(AccountText.kind(account, in: status)).font(.callout).foregroundStyle(.secondary)
                AccountProblems(account: account)
                ConnectionStatus(account: account)
            }
            Spacer(minLength: 12)
            if account.kind != .apiKey { numbers(quota) }
            Button("Use", action: use)
                .disabled(store.isRunning(.use(account.id)))
                .accessibilityLabel("Use \(account.name)")
            AccountMenu(name: account.name) { menu }
        }
        .padding(.vertical, 4)
    }

    private func numbers(_ quota: Quota?) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            if let quota {
                line(quota.fiveHour, name: "5 hours")
                line(quota.sevenDay, name: "7 days")
                Text(TimeText().ago(quota.updated, now: store.now))
            } else {
                Text(AccountText.noQuota)
            }
        }
        .font(.callout)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }

    @ViewBuilder private func line(_ window: QuotaWindow?, name: String) -> some View {
        if let window {
            Text("\(Text("\(window.left)%").fontWeight(.semibold).foregroundStyle(.primary)) of \(name)")
                .help(TimeText().reset(window.resetDate, now: store.now))
        } else {
            Text("\(name): no data yet")
        }
    }
}
