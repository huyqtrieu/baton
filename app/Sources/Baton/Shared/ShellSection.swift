import SwiftUI

/// Makes `claude` in terminals and in Orca go through Baton. Without it only `baton run` does.
struct ShellSection: View {
    @Environment(AppStore.self) private var store
    var state: String
    @State private var problem: String?

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { state != "off" }, set: { on in Task { problem = await store.setShell(on: on) } })) {
                SettingTitle("Use Baton when you type claude", symbol: "terminal.fill", color: .indigo)
                Text(note).fixedSize(horizontal: false, vertical: true)
            }
            .disabled(state == "manual" || store.isRunning(.shell))
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var note: String {
        switch state {
        case "on": "On for Warp, iTerm, Terminal and Orca. Restart tabs and apps that were already open."
        case "manual": "You added it to .zshrc yourself. To turn it off, delete the baton shell-init line in that file."
        default: "For Warp, iTerm, Terminal and Orca. Baton adds a block at the end of .zshrc, and removes only that block when you turn this off. While it is off, open sessions with ~/.local/bin/baton run."
        }
    }
}