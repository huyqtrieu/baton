import BatonKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        Group {
            if let status = store.status {
                SettingsForm(status: status)
            } else {
                ContentUnavailableView(
                    "Chưa đọc được cài đặt", systemImage: "exclamationmark.triangle", description: Text(store.loadError ?? "Đang đọc…"))
            }
        }
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .navigationTitle("Cài đặt")
    }
}

private struct SettingsForm: View {
    @Environment(AppStore.self) private var store
    var status: Status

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
                    title: "Cảnh báo khi còn", symbol: "bell.badge.fill", color: .red, note: "Cho cả khung 5 giờ và 7 ngày",
                    value: status.thresholdLeft, range: 1...50, isRunning: store.isRunning(.warning)
                ) { left in
                    problem = await store.setWarning(left: left)
                    return problem == nil
                }
            }
            LoginItemSection()
            ShellSection(state: status.shell, command: status.claudeCommand)
            Section {
                Picker(selection: Binding(get: { status.refreshMin }, set: { minutes in Task { problem = await store.setRefresh(minutes: minutes) } })) {
                    ForEach(intervals, id: \.self) { Text($0 == 0 ? "Tắt" : "Mỗi \($0) phút").tag($0) }
                } label: {
                    SettingTitle("Tự cập nhật quota", symbol: "arrow.clockwise", color: .blue)
                    Text("Khi app đang mở. Account chính, Antigravity và Codex không tốn quota. Token tốn một câu rất ngắn mỗi lần, và chỉ khi khung 5 giờ đang chạy.")
                }
                .disabled(store.isRunning(.interval))
            }
            Section {
                Toggle(isOn: Binding(get: { status.autoSwitch }, set: { $0 ? (confirming = true) : set(on: false) })) {
                    SettingTitle("Tự dùng API key cho phiên mới", symbol: "creditcard.fill", color: .green)
                    Text(note)
                }
                .accessibilityLabel("Tự dùng API key cho phiên mới")
                .accessibilityHint(note)
                .focused($toggleFocused)
                .disabled(!status.autoSwitch && status.backupAccount == nil || store.isRunning(.auto))
                if let version = status.pausedClaude {
                    LabeledContent {
                        Button("Vẫn dùng") { Task { problem = await store.acceptClaude(version) } }
                            .disabled(store.isRunning(.auto))
                    } label: {
                        Label("Đang tạm dừng", systemImage: "pause.circle.fill").foregroundStyle(.orange)
                        Text("Baton chưa được thử với Claude Code \(version). Nếu quota vẫn hiện đúng thì có thể dùng tiếp.")
                    }
                }
                if status.autoSwitch {
                    ThresholdRow(
                        title: "Dùng API key khi còn", symbol: "gauge.with.dots.needle.33percent", color: .orange, note: "Chỉ tính khung 5 giờ, không cao hơn mức cảnh báo",
                        value: status.autoLeft, range: 1...max(1, status.thresholdLeft), isRunning: store.isRunning(.auto)
                    ) { left in
                        problem = await store.setAutoThreshold(left: left)
                        return problem == nil
                    }
                }
            } footer: {
                Text("Baton không bao giờ tự chuyển sang subscription khác.").frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.willHide)) { _ in confirming = false }
        .confirmationDialog("Tự dùng API key và tốn tiền?", isPresented: $confirming) {
            Button("Bật") { set(on: true) }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text("Khi khung 5 giờ còn \(status.autoLeft)% trở xuống, phiên mới sẽ dùng \(status.backupAccount?.name ?? "API key") đến giờ reset và tính tiền theo lượng dùng. Baton không giới hạn được số tiền: hãy đặt hạn mức chi tiêu trong Claude Console.")
        }
    }

    /// The usual choices, and the current one when it was set in Terminal.
    private var intervals: [Int] { Set([0, 1, 5, 10, 15, 30, 60, status.refreshMin]).sorted() }

    private var note: String {
        guard let key = status.backupAccount else { return "Chưa có API key. Hãy thêm một API key ở màn hình Tài khoản trước." }
        return "Khi gần hết quota 5 giờ, phiên mới dùng \(key.name) đến giờ reset. Tốn tiền."
    }

    private func set(on: Bool) {
        Task {
            problem = await store.setAuto(on: on, left: nil)
            toggleFocused = true
        }
    }
}

/// A title with a small coloured icon, as in System Settings.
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

/// A percentage that is sent once the user stops changing it.
private struct ThresholdRow: View {
    var title: String
    var symbol: String
    var color: Color
    var note: String
    var value: Int
    var range: ClosedRange<Int>
    var isRunning: Bool
    /// Says whether it worked.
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
