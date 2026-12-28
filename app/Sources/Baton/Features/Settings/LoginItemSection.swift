import ServiceManagement
import SwiftUI

/// Starts Baton in the menu bar when the user logs in to the Mac. macOS keeps the setting, not Baton.
struct LoginItemSection: View {
    @State private var state = SMAppService.mainApp.status
    @State private var problem: String?

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { state == .enabled || state == .requiresApproval }, set: set)) {
                SettingTitle("Mở khi đăng nhập Mac", symbol: "power", color: .gray)
                Text("Baton chạy nền trên thanh menu, không mở cửa sổ.")
            }
            if state == .requiresApproval {
                LabeledContent {
                    Button("Mở Cài đặt hệ thống") { SMAppService.openSystemSettingsLoginItems() }
                } label: {
                    Label("macOS đang chặn. Hãy cho phép Baton trong Mục đăng nhập.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
        }
        // The user can also change it in System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in state = SMAppService.mainApp.status }
    }

    private func set(_ on: Bool) {
        problem = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            problem = "macOS không cho đổi. Hãy thử trong Cài đặt hệ thống, phần Mục đăng nhập."
        }
        state = SMAppService.mainApp.status
        if state == .requiresApproval { problem = nil }
    }
}
