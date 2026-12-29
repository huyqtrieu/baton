import BatonKit
import SwiftUI

/// The plans of the other tools. They are only shown: Baton does not switch or start them.
struct ToolsSection: View {
    @Environment(AppStore.self) private var store
    var status: Status

    var body: some View {
        if !status.otherLogins.isEmpty {
            Section {
                ForEach(status.otherLogins) { LoginRow(login: $0, warning: status.thresholdLeft) }
            } header: {
                Text("Other tools")
            } footer: {
                Text("The plans signed in on this Mac. Baton only reads their quota and does not change the accounts of other tools.")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct LoginRow: View {
    @Environment(AppStore.self) private var store
    var login: Login
    var warning: Int

    var body: some View {
        let groups = login.groups(at: store.now)
        HStack(spacing: 14) {
            ToolIcon(tool: login.tool, size: 46).opacity(login.current ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(LoginText.tool(login)).font(.body.weight(.semibold)).foregroundStyle(.primary)
                if !login.email.isEmpty {
                    Text(login.email).lineLimit(1).truncationMode(.middle).help(login.email)
                }
                if !login.current { Label("No longer signed in", systemImage: "person.slash") }
                if !login.problem.isEmpty { Text(login.problem).fixedSize(horizontal: false, vertical: true) }
                if login.updatedMs > 0 { Text(TimeText().ago(login.updated, now: store.now)) }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .layoutPriority(1)
            Spacer(minLength: 12)
            if groups.isEmpty {
                if !login.email.isEmpty { Text(AccountText.noQuota).font(.callout).foregroundStyle(.secondary) }
            } else {
                // Side by side, or below each other in a narrow window.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 22) { blocks(groups) }
                    VStack(alignment: .leading, spacing: 10) { blocks(groups) }
                }
                .opacity(login.current ? 1 : 0.6)
            }
            if !login.current {
                AccountMenu(name: "\(LoginText.tool(login)) \(login.email)", help: "Remove from the list") {
                    Button("Remove from the list", systemImage: "minus.circle") { Task { await store.forget(login) } }
                        .disabled(store.isRunning(.forget(login.id)))
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func blocks(_ groups: [(name: String, limits: [Limit])]) -> some View {
        ForEach(groups, id: \.name) { group in
            HStack(spacing: 10) {
                LimitRing(limits: group.limits, warning: warning, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    if !group.name.isEmpty { Text(group.name).font(.caption).foregroundStyle(.secondary) }
                    ForEach(Array(group.limits.enumerated()), id: \.offset) { line($0.element) }
                }
            }
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
    }

    private func line(_ limit: Limit) -> some View {
        let color: AnyShapeStyle = limit.left <= warning ? AnyShapeStyle(.red) : AnyShapeStyle(.primary)
        return Text("\(Text("\(limit.left)%").fontWeight(.semibold).foregroundStyle(color)) of \(LoginText.span(limit.minutes))")
            .font(.callout)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .help(limit.resetsAt == 0 ? "This window has not started" : TimeText().reset(Date(timeIntervalSince1970: Double(limit.resetsAt)), now: store.now))
            .accessibilityLabel("\(limit.left)% left in the \(LoginText.window(limit.minutes))")
    }
}
