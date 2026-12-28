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
                Text("Công cụ khác")
            } footer: {
                Text("Các gói đang đăng nhập trên máy này. Baton chỉ xem quota, không đổi account của công cụ khác.")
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
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: login.tool == "codex" ? "chevron.left.forwardslash.chevron.right" : login.tool == "antigravity" ? "sparkles" : "person.fill")
                .foregroundStyle(.secondary)
                .frame(width: 46, height: 46)
                .background(.quaternary.opacity(0.6), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(LoginText.tool(login)).fontWeight(.semibold)
                if !login.email.isEmpty { Text(login.email).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
                if !login.current { Text("Không còn đăng nhập").font(.callout).foregroundStyle(.secondary) }
                if !login.problem.isEmpty {
                    Text(login.problem).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            if !login.email.isEmpty { numbers }
            if !login.current {
                AccountMenu(name: "\(LoginText.tool(login)) \(login.email)") {
                    Button("Bỏ khỏi danh sách") { Task { await store.forget(login) } }
                        .disabled(store.isRunning(.forget(login.id)))
                }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var numbers: some View {
        let groups = login.groups(at: store.now)
        VStack(alignment: .trailing, spacing: 6) {
            if groups.isEmpty { Text(AccountText.noQuota) }
            ForEach(groups, id: \.name) { group in
                VStack(alignment: .trailing, spacing: 2) {
                    if !group.name.isEmpty { Text(group.name) }
                    ForEach(Array(group.limits.enumerated()), id: \.offset) { line($0.element) }
                }
                .accessibilityElement(children: .combine)
            }
            if login.updatedMs > 0 { Text(TimeText().ago(login.updated, now: store.now)) }
        }
        .font(.callout)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }

    private func line(_ limit: Limit) -> some View {
        let low = limit.left <= warning
        return HStack(spacing: 5) {
            Circle().fill(Level(left: limit.left, warning: warning).color).frame(width: 7, height: 7).accessibilityHidden(true)
            Text("\(Text("\(limit.left)%").fontWeight(.semibold).foregroundStyle(low ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))) trong \(LoginText.span(limit.minutes))")
        }
        .help(limit.resetsAt == 0 ? "Khung này chưa bắt đầu" : TimeText().reset(Date(timeIntervalSince1970: Double(limit.resetsAt)), now: store.now))
    }
}
