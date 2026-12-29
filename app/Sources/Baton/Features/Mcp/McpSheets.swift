import BatonKit
import SwiftUI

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
        McpForm(title: isNew ? "Add profile" : "Rename profile", action: isNew ? "Add" : "Rename", problem: problem, canSubmit: !clean.isEmpty, isRunning: isRunning, submit: submit) {
            Section {
                TextField("Name", text: $name, prompt: Text("For example: Client A")).focused($focused)
            } footer: {
                if isNew { Text("Usually the name of the client. You add connections later.").frame(maxWidth: .infinity, alignment: .leading) }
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

struct ServerSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var profile: Mcp.Profile

    @State private var service = McpText.Service.jira
    @State private var name = ""
    @State private var url = ""
    @State private var account = ""
    @State private var accounts: Result<[String], CoreError>?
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
            title: "Add a connection to \(profile.name)", action: service == .github ? "Add" : "Add and sign in", problem: problem, canSubmit: canSubmit, isRunning: isRunning, submit: submit
        ) {
            Section {
                Picker("Service", selection: $service) {
                    ForEach(McpText.Service.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
                switch service {
                case .jira, .notion: EmptyView()
                case .github: github
                case .custom:
                    TextField("Name", text: $name, prompt: Text("For example: figma"))
                    TextField("Address", text: $url, prompt: Text("https://…/mcp")).textContentType(.URL)
                }
            } footer: {
                Text(note).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task {
            let found = await store.githubAccounts()
            accounts = found
            account = (try? found.get())?.first ?? ""
        }
    }

    @ViewBuilder private var github: some View {
        switch accounts {
        case .success(let accounts):
            if accounts.isEmpty {
                Text("No account yet. Run \(Text("gh auth login --web").monospaced()) in Terminal, then open this sheet again.").textSelection(.enabled)
            } else {
                Picker("Account", selection: $account) { ForEach(accounts, id: \.self) { Text($0).tag($0) } }
            }
        case .failure(let error): Text(error.message).textSelection(.enabled)
        case nil: LabeledContent("Account") { ProgressView().controlSize(.small) }
        }
    }

    private var note: String {
        switch service {
        case .jira, .notion: "The browser will open the sign-in page. Choose the right account for \(profile.name), because the browser may be signed in to another client."
        case .github: "Uses an account that is signed in to the gh command. Baton only reads the token when Claude connects and does not store it."
        case .custom: "Only works for MCP over https with a sign-in page. Do not put a password or a token in the address."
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
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(isRunning) }
            ToolbarItem(placement: .confirmationAction) { Button(action, action: submit).disabled(!canSubmit || isRunning) }
        }
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .interactiveDismissDisabled(isRunning)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
