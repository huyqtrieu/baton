import SwiftUI

/// Makes `claude` in Warp, iTerm and Terminal go through Baton. Without it only `baton run` does.
struct ShellSection: View {
    @Environment(AppStore.self) private var store
    var state: String

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { state != "off" }, set: { on in Task { await store.setShell(on: on) } })) {
                SettingTitle("Dùng Baton khi gõ claude", symbol: "terminal.fill", color: .indigo)
                Text(note).fixedSize(horizontal: false, vertical: true)
            }
            .disabled(state == "manual" || store.isRunning(.shell))
        }
    }

    private var note: String {
        switch state {
        case "on": "Đang bật cho Warp, iTerm và Terminal. Tab mở từ trước cần mở lại."
        case "manual": "Bạn đã tự thêm vào ~/.zshrc. Muốn tắt, hãy xóa dòng baton shell-init trong file đó."
        default: "Cho Warp, iTerm và Terminal. Baton cài lệnh baton và thêm một đoạn vào cuối ~/.zshrc, tắt thì gỡ đúng đoạn đó. Khi đang tắt, mở phiên bằng baton run."
        }
    }
}
