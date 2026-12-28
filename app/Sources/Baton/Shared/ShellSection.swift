import AppKit
import SwiftUI

/// Makes `claude` in Warp, iTerm and Terminal go through Baton, and shows what to set in Orca.
/// Without it only `baton run` does.
struct ShellSection: View {
    @Environment(AppStore.self) private var store
    var state: String
    var command: String

    @State private var copied = false

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { state != "off" }, set: { on in Task { await store.setShell(on: on) } })) {
                SettingTitle("Dùng Baton khi gõ claude", symbol: "terminal.fill", color: .indigo)
                Text(note).fixedSize(horizontal: false, vertical: true)
            }
            .disabled(state == "manual" || store.isRunning(.shell))
            if state != "off", !command.isEmpty {
                LabeledContent {
                    Button(copied ? "Đã chép" : "Chép đường dẫn", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                        copied = true
                    }
                } label: {
                    SettingTitle("Dùng Baton trong Orca", symbol: "bubble.left.and.text.bubble.right.fill", color: .cyan)
                    Text("Trong Orca, mở Settings → Agents → Claude Code rồi dán đường dẫn vào ô Command. Để account của Orca ở System default.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .help(command)
            }
        }
    }

    private var note: String {
        switch state {
        case "on": "Đang bật cho Warp, iTerm và Terminal. Tab mở từ trước cần mở lại."
        case "manual": "Bạn đã tự thêm vào ~/.zshrc. Muốn tắt, hãy xóa dòng baton shell-init trong file đó."
        default: "Cho Warp, iTerm, Terminal và Orca. Baton cài lệnh baton và thêm một đoạn vào cuối ~/.zshrc, tắt thì gỡ đúng đoạn đó. Khi đang tắt, mở phiên bằng baton run."
        }
    }
}
