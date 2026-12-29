import ServiceManagement
import SwiftUI

/// Removes what Baton set up and then the app itself. Deleting the app in Finder also works: the command
/// notices it at the next terminal, but it never deletes tokens.
struct UninstallSection: View {
    @Environment(AppStore.self) private var store
    var quit: () -> Void
    @State private var confirming = PreviewOptions.confirmsUninstall
    @State private var problem: String?

    var body: some View {
        Section {
            LabeledContent {
                Button("Uninstall…", role: .destructive) { confirming = true }.disabled(store.isRunning(.uninstall))
            } label: {
                SettingTitle("Uninstall Baton", symbol: "trash.fill", color: .red)
                Text("Removes the block in .zshrc and the baton command, and moves the app to the Trash.").fixedSize(horizontal: false, vertical: true)
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.willHide)) { _ in confirming = false }
        .confirmationDialog("Uninstall Baton?", isPresented: $confirming) {
            Button("Uninstall, keep accounts") { uninstall(deletingData: false) }
            Button("Uninstall and delete accounts", role: .destructive) { uninstall(deletingData: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("After this, claude opens Claude Code directly. Your Claude Code sign-in does not change. Deleting the accounts also deletes their tokens, API keys and MCP sign-ins, and cannot be undone.")
        }
    }

    private func uninstall(deletingData: Bool) {
        Task {
            problem = await store.uninstall(deletingData: deletingData)
            guard problem == nil, !CoreFactory.isPreview else { return }
            try? await SMAppService.mainApp.unregister()
            if deletingData, let own = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: own) }
            do {
                try await NSWorkspace.shared.recycle([Bundle.main.bundleURL])
                quit()
            } catch {
                problem = "The setup is removed, but macOS did not let Baton move itself to the Trash. Quit Baton and delete the app in Finder."
            }
        }
    }
}
