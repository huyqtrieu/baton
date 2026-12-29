import BatonKit
import SwiftUI

struct MenuBarLabel: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    /// Called once, when the item appears at launch, with what opens the main window.
    var ready: (@escaping () -> Void) -> Void

    var body: some View {
        HStack {
            if store.isStale {
                Image(systemName: "exclamationmark.triangle")
            } else {
                Image(nsImage: BatonGlyph.image(filled: AccountText.menuBands(store.status, now: store.now)))
            }
            let title = AccountText.menuTitle(store.status, now: store.now)
            if !title.isEmpty { Text(title) }
        }
        .task { ready { openWindow(id: "main") } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(store.isStale ? "Baton. Old numbers. \(spoken)" : "Baton. \(spoken)")
    }

    private var spoken: String {
        if let key = store.status?.fallbackAccount(at: store.now) { return "New sessions use \(key.name) and cost money" }
        guard let status = store.status, let account = status.activeAccount else { return AccountText.noQuota }
        return "\(status.shownName(account)). \(AccountText.spoken(account.quota?.live(at: store.now)))"
    }
}
