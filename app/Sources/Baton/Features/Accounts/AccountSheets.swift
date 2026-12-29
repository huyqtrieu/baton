import BatonKit
import SwiftUI

enum AccountSheet: Identifiable {
    case add, replace(Account), rename(Account)

    var id: String {
        switch self {
        case .add: "add"
        case .replace(let account): "replace \(account.id)"
        case .rename(let account): "rename \(account.id)"
        }
    }
}

struct AccountSheetView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var sheet: AccountSheet

    @State private var form = AccountForm()
    @State private var problem: String?
    @State private var presence = Presence()
    @FocusState private var focus: Field?

    private enum Field { case name, secret }

    /// A class, because a request that is still running looks at it after the sheet has closed.
    private final class Presence { var isOver = false }

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .top], 20)
                .accessibilityAddTraits(.isHeader)
            Form {
                switch sheet {
                case .add: addFields
                case .replace(let account): replaceFields(account)
                case .rename: nameField
                }
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .formStyle(.grouped)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }.disabled(isRunning)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(action) { submit() }.disabled(!canSubmit || isRunning)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .interactiveDismissDisabled(isRunning)
        .onAppear {
            if case .rename(let account) = sheet { form.name = account.name }
            if case .replace(let account) = sheet {
                form.kind = account.kind
                focus = .secret
            } else {
                focus = .name
            }
        }
        .onDisappear { form.secret = "" }
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.willHide)) { _ in
            form.secret = ""
            presence.isOver = true
        }
    }

    @ViewBuilder private var addFields: some View {
        Section {
            Picker("Type", selection: $form.kind) {
                Text("Long-lived token").tag(AccountKind.token)
                Text("API key").tag(AccountKind.apiKey)
            }
            .pickerStyle(.segmented)
            nameField
            secretField
        } footer: {
            hint
        }
        if form.kind == .token {
            Section {
                Toggle("Token created earlier", isOn: $form.knowsCreated)
                if form.knowsCreated {
                    DatePicker("Created on", selection: $form.created, in: ...Date(), displayedComponents: .date)
                }
            } footer: {
                Text("A token is valid for 1 year. Without a date, the year starts today.").frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func replaceFields(_ account: Account) -> some View {
        Section {
            LabeledContent("Account", value: account.name)
            secretField
        } footer: {
            hint
        }
    }

    private var nameField: some View {
        TextField("Name", text: $form.name, prompt: Text("For example: Second Gmail")).focused($focus, equals: .name)
    }

    private var secretField: some View {
        SecretEntry(kind: form.kind, secret: $form.secret).focused($focus, equals: .secret)
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: 4) {
            if form.kind == .apiKey {
                Text("Create the API key in Claude Console. An API key costs money for what you use.")
            } else {
                Text("Run \(Text("claude setup-token").monospaced()) in Terminal, sign in to the right account, then copy the token.")
            }
            Text("Kept in the Keychain of this Mac. The app sends one very short question right away to test it.")
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: String {
        switch sheet {
        case .add: "Add account"
        case .replace(let account): account.kind == .apiKey ? "Replace API key" : "Replace token"
        case .rename: "Rename account"
        }
    }

    private var action: String {
        switch sheet {
        case .add: "Add"
        case .replace: "Replace"
        case .rename: "Rename"
        }
    }

    private var canSubmit: Bool {
        switch sheet {
        case .add: form.canAdd
        case .replace: form.isSecretFit
        case .rename(let account): !form.cleanName.isEmpty && form.cleanName != account.name
        }
    }

    private var isRunning: Bool {
        switch sheet {
        case .add: store.isRunning(.add)
        case .replace(let account): store.isRunning(.replace(account.id))
        case .rename(let account): store.isRunning(.rename(account.id))
        }
    }

    private func submit() {
        problem = nil
        let secret = form.takeSecret()
        Task {
            let failure: String?
            switch sheet {
            case .add:
                failure = await store.add(name: form.cleanName, kind: form.kind, secret: secret, created: form.creationDate)
            case .replace(let account):
                failure = await store.replaceSecret(of: account.id, with: secret)
            case .rename(let account):
                failure = await store.rename(account.id, to: form.cleanName)
            }
            problem = failure
            if presence.isOver {
                if let problem = failure { store.show(problem: problem) }
            } else if failure == nil {
                dismiss()
            } else if case .rename = sheet {
                focus = .name
            } else {
                // The secret was cleared when it was sent, so it has to be pasted again.
                focus = .secret
            }
        }
    }
}
