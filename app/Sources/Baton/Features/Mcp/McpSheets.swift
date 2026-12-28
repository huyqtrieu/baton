import BatonKit
import SwiftUI

/// Names a new profile, or renames one.
struct ProfileSheet: View {
    enum Purpose: Identifiable {
        case add, rename(Mcp.Profile)

        var id: String {
            switch self {
            case .add: "add"
            case .rename(let profile): profile.id
            }
        }
    }

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var purpose: Purpose

    @State private var name = ""
    @State private var problem: String?
    @State private var isRunning = false
    @FocusState private var focused: Bool

    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isNew: Bool { if case .add = purpose { true } else { false } }

    var body: some View {
        McpForm(title: isNew ? "Thêm profile" : "Đổi tên profile", action: isNew ? "Thêm" : "Đổi tên", problem: problem, canSubmit: !clean.isEmpty, isRunning: isRunning, submit: submit) {
            Section {
                TextField("Tên", text: $name, prompt: Text("Ví dụ: Client A")).focused($focused)
            } footer: {
                if isNew { Text("Thường là tên client. Kết nối được thêm sau.").frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
        .onAppear {
            if case .rename(let profile) = purpose { name = profile.name }
            focused = true
        }
    }

    private func submit() {
        isRunning = true
        Task {
            switch purpose {
            case .add: problem = await store.change(.addProfile(clean))
            case .rename(let profile): problem = await store.change(.renameProfile(profile.id, to: clean))
            }
            isRunning = false
            if problem == nil { dismiss() }
        }
    }
}

/// Adds a connection to a profile.
struct ServerSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var profile: Mcp.Profile

    @State private var service = McpText.Service.jira
    @State private var name = ""
    @State private var url = ""
    @State private var account = ""
    /// Nil while `gh` is being asked.
    @State private var accounts: [String]?
    @State private var problem: String?
    @State private var isRunning = false

    private var canSubmit: Bool {
        switch service {
        case .jira, .notion: true
        case .github: !account.isEmpty
        case .custom: !name.trimmingCharacters(in: .whitespaces).isEmpty && !url.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    var body: some View {
        McpForm(
            title: "Thêm kết nối cho \(profile.name)", action: service == .github ? "Thêm" : "Thêm và đăng nhập", problem: problem, canSubmit: canSubmit, isRunning: isRunning, submit: submit
        ) {
            Section {
                Picker("Dịch vụ", selection: $service) {
                    ForEach(McpText.Service.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
                switch service {
                case .jira, .notion: EmptyView()
                case .github: github
                case .custom:
                    TextField("Tên", text: $name, prompt: Text("Ví dụ: figma"))
                    TextField("Địa chỉ", text: $url, prompt: Text("https://…/mcp")).textContentType(.URL)
                }
            } footer: {
                Text(note).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task {
            let found = await store.githubAccounts()
            accounts = found
            account = found.first ?? ""
        }
    }

    @ViewBuilder private var github: some View {
        if let accounts {
            if accounts.isEmpty {
                Text("Chưa có account nào. Chạy \(Text("gh auth login --web").monospaced()) trong Terminal rồi mở lại bảng này.").textSelection(.enabled)
            } else {
                Picker("Account", selection: $account) { ForEach(accounts, id: \.self) { Text($0).tag($0) } }
            }
        } else {
            LabeledContent("Account") { ProgressView().controlSize(.small) }
        }
    }

    private var note: String {
        switch service {
        case .jira, .notion: "Trình duyệt sẽ mở trang đăng nhập. Hãy chọn đúng tài khoản của \(profile.name), vì trình duyệt có thể đang đăng nhập client khác."
        case .github: "Dùng account đã đăng nhập trong lệnh gh. Baton chỉ lấy token lúc Claude kết nối và không lưu lại."
        case .custom: "Chỉ nhận MCP qua https có trang đăng nhập. Đừng đặt mật khẩu hay token trong địa chỉ."
        }
    }

    private func submit() {
        isRunning = true
        Task {
            problem = await store.addServer(
                profile: profile.id, service: service.rawValue, name: service == .custom ? name : "", url: service == .custom ? url : "", account: service == .github ? account : "")
            isRunning = false
            if problem == nil { dismiss() }
        }
    }
}

/// The frame both sheets share.
private struct McpForm<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    var action: String
    var problem: String?
    var canSubmit: Bool
    var isRunning: Bool
    var submit: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding([.horizontal, .top], 20).accessibilityAddTraits(.isHeader)
            Form {
                content
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                }
            }
            .formStyle(.grouped)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() }.disabled(isRunning) }
            ToolbarItem(placement: .confirmationAction) { Button(action, action: submit).disabled(!canSubmit || isRunning) }
        }
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .interactiveDismissDisabled(isRunning)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
