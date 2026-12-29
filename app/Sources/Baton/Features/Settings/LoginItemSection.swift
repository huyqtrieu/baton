import ServiceManagement
import SwiftUI

/// Starts Baton in the menu bar when the user logs in to the Mac. macOS keeps the setting, not Baton.
struct LoginItemSection: View {
    @State private var state = SMAppService.mainApp.status
    @State private var problem: String?

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { state == .enabled || state == .requiresApproval }, set: set)) {
                SettingTitle("Open when you log in to the Mac", symbol: "power", color: .gray)
                Text("Baton runs in the menu bar and opens no window.")
            }
            if state == .requiresApproval {
                LabeledContent {
                    Button("Open System Settings") { SMAppService.openSystemSettingsLoginItems() }
                } label: {
                    Label("macOS is blocking this. Allow Baton in Login Items.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in state = SMAppService.mainApp.status }
    }

    private func set(_ on: Bool) {
        problem = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            problem = "macOS did not allow the change. Try it in System Settings, under Login Items."
        }
        state = SMAppService.mainApp.status
        if state == .requiresApproval { problem = nil }
    }
}
