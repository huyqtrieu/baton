import BatonKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    var quit: () -> Void

    var body: some View {
        Group {
            if let status = store.status {
                SettingsForm(status: status, quit: quit)
            } else {
                ContentUnavailableView(
                    "Could not read the settings", systemImage: "exclamationmark.triangle", description: Text(store.loadError ?? "Reading…"))
            }
        }
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .navigationTitle("Settings")
    }
}

private struct SettingsForm: View {
    @Environment(AppStore.self) private var store
    var status: Status
    var quit: () -> Void

    @State private var confirming = PreviewOptions.confirmsAuto
    @State private var problem: String?
    @FocusState private var toggleFocused: Bool

    var body: some View {
        Form {
            if let shown = problem ?? store.loadError {
                Label(shown, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
            }
            Section {
                ThresholdRow(
                    title: "Warn when quota is down to", symbol: "bell.badge.fill", color: .red, note: "For both the 5-hour and the 7-day window",
                    value: status.thresholdLeft, range: 1...50, isRunning: store.isRunning(.warning)
                ) { left in
                    problem = await store.setWarning(left: left)
                    return problem == nil
                }
            }
            LoginItemSection()
            ShellSection(state: status.shell)
            Section {
                Picker(selection: Binding(get: { status.refreshMin }, set: { minutes in Task { problem = await store.setRefresh(minutes: minutes) } })) {
                    ForEach(intervals, id: \.self) { Text($0 == 0 ? "Off" : "Every \(TimeText.count($0, "minute"))").tag($0) }
                } label: {
                    SettingTitle("Update quota automatically", symbol: "arrow.clockwise", color: .blue)
                    Text("While the app is open. This uses no quota for the main account, Antigravity and Codex. A token costs one very short question each time, and only while its 5-hour window is running.")
                }
                .disabled(store.isRunning(.interval))
            }
            Section {
                Toggle(isOn: Binding(get: { status.autoSwitch }, set: { $0 ? (confirming = true) : set(on: false) })) {
                    SettingTitle("Use the API key automatically", symbol: "creditcard.fill", color: .green)
                    Text(note)
                }
                .accessibilityLabel("Use the API key automatically")
                .accessibilityHint(note)
                .focused($toggleFocused)
                .disabled(!status.autoSwitch && status.backupAccount == nil || store.isRunning(.auto))
                if let version = status.pausedClaude {
                    LabeledContent {
                        Button("Use anyway") { Task { problem = await store.acceptClaude(version) } }
                            .disabled(store.isRunning(.auto))
                    } label: {
                        Label("Paused", systemImage: "pause.circle.fill").foregroundStyle(.orange)
                        Text("Baton has not been tested with Claude Code \(version). If the quota still looks right, you can go on using it.")
                    }
                }
                if status.autoSwitch {
                    ThresholdRow(
                        title: "Use the API key when down to", symbol: "gauge.with.dots.needle.33percent", color: .orange, note: "Only for the 5-hour window, not higher than the warning level",
                        value: status.autoLeft, range: 1...max(1, status.thresholdLeft), isRunning: store.isRunning(.auto)
                    ) { left in
                        problem = await store.setAutoThreshold(left: left)
                        return problem == nil
                    }
                }
            } footer: {
                Text("Baton never switches to another subscription on its own.").frame(maxWidth: .infinity, alignment: .leading)
            }
            UninstallSection(quit: quit)
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.willHide)) { _ in confirming = false }
        .confirmationDialog("Use the API key automatically and pay for it?", isPresented: $confirming) {
            Button("Turn on") { set(on: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("When the 5-hour window has \(status.autoLeft)% left or less, new sessions will use \(status.backupAccount?.name ?? "API key") until the reset and cost money for what they use. Baton cannot limit the amount, so set a spending limit in Claude Console.")
        }
    }

    /// The usual choices, and the current one when it was set in Terminal.
    private var intervals: [Int] { Set([0, 1, 5, 10, 15, 30, 60, status.refreshMin]).sorted() }

    private var note: String {
        guard let key = status.backupAccount else { return "No API key yet. Add one on the Accounts screen first." }
        return "When the 5-hour window is almost used up, new sessions use \(key.name) until the reset. This costs money."
    }

    private func set(on: Bool) {
        Task {
            problem = await store.setAuto(on: on, left: nil)
            toggleFocused = true
        }
    }
}

struct SettingTitle: View {
    var title: String
    var symbol: String
    var color: Color

    init(_ title: String, symbol: String, color: Color) {
        self.title = title
        self.symbol = symbol
        self.color = color
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(color.gradient, in: .rect(cornerRadius: 5))
                .accessibilityHidden(true)
            Text(title)
        }
    }
}

private struct ThresholdRow: View {
    var title: String
    var symbol: String
    var color: Color
    var note: String
    var value: Int
    var range: ClosedRange<Int>
    var isRunning: Bool
    var save: (Int) async -> Bool

    @State private var draft: Int
    @FocusState private var focused: Bool

    init(title: String, symbol: String, color: Color, note: String, value: Int, range: ClosedRange<Int>, isRunning: Bool, save: @escaping (Int) async -> Bool) {
        self.title = title
        self.symbol = symbol
        self.color = color
        self.note = note
        self.value = value
        self.range = range
        self.isRunning = isRunning
        self.save = save
        _draft = State(initialValue: value)
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                Text("\(draft)%").monospacedDigit()
                Stepper(title, value: $draft, in: range)
                    .labelsHidden()
                    .focused($focused)
                    .accessibilityValue("\(draft)%")
            }
        } label: {
            SettingTitle(title, symbol: symbol, color: color)
            Text(note)
        }
        .disabled(isRunning)
        .task(id: draft) {
            guard draft != value else { return }
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { send() }
        }
        .onChange(of: value) { draft = value }
        // Closing the window must not lose a change that was still waiting.
        .onDisappear { if draft != value && !isRunning { send() } }
    }

    private func send() {
        let wanted = draft
        let hadFocus = focused
        Task {
            if await !save(wanted) { draft = value }
            if hadFocus { focused = true }
        }
    }
}
