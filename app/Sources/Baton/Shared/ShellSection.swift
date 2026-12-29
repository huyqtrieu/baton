import SwiftUI

/// Makes `claude` in terminals and in Orca go through Baton. Without it only `baton run` does.
struct ShellSection: View {
    @Environment(AppStore.self) private var store
    var state: String
    @State private var problem: String?

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { state != "off" }, set: { on in Task { problem = await store.setShell(on: on) } })) {
                SettingTitle("Dùng Baton khi gõ claude", symbol: "terminal.fill", color: .indigo)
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
        case "on": "Đang bật cho Warp, iTerm, Terminal và Orca. Tab và app mở từ trước cần mở lại."
        case "manual": "Bạn đã tự thêm vào .zshrc. Muốn tắt, hãy xóa dòng baton shell-init trong file đó."
        default: "Cho Warp, iTerm, Terminal và Orca. Baton thêm một đoạn vào cuối .zshrc, tắt thì gỡ đúng đoạn đó. Khi đang tắt, mở phiên bằng ~/.local/bin/baton run."
        }
    }
}