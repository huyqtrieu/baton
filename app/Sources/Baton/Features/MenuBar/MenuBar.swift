import BatonKit
import SwiftUI

struct MenuBarLabel: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        HStack {
            Image(systemName: store.isStale ? "exclamationmark.triangle" : AccountText.menuSymbol(store.status, now: store.now))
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
