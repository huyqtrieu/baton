import BatonKit
import SwiftUI

struct ProfilesView: View {
    @Environment(AppStore.self) private var store
    var mcp: Mcp

    @State private var naming: ProfileSheet.Purpose?
    @State private var adding: Mcp.Profile?
    @State private var removing: Mcp.Profile?

    var body: some View {
        Group {
            if mcp.profiles.isEmpty {
                ContentUnavailableView {
                    Label("Chưa có profile", systemImage: Screen.mcp.symbol)
                } description: {
                    Text("Mỗi profile là Jira, GitHub, Notion của một client. Project dùng profile nào thì Claude chỉ thấy kết nối của client đó.")
                } actions: {
                    Button("Thêm profile…") { naming = .add }.buttonStyle(.borderedProminent)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
                            ForEach(mcp.profiles) { profile in
                                ProfileCard(profile: profile, mcp: mcp, add: { adding = profile }, rename: { naming = .rename(profile) }, remove: { removing = profile })
                            }
                        }
                        SharedServers(mcp: mcp)
                    }
                    .padding(20)
                }
            }
        }
        .toolbar {
            Button("Thêm profile", systemImage: "plus") { naming = .add }.help("Thêm profile (⌘N)").keyboardShortcut("n")
        }
        .task { await store.recheckServers(at: Date()) }
        .sheet(item: $naming) { ProfileSheet(purpose: $0) }
        .sheet(item: $adding) { ServerSheet(profile: $0) }
        .confirmationDialog(
            "Xóa profile \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing
        ) { profile in
            Button("Xóa profile", role: .destructive) { Task { await store.changeShowingError(.removeProfile(profile.id)) } }
            Button("Hủy", role: .cancel) {}
        } message: { profile in
            let used = McpText.projects(of: profile, in: mcp)
            Text("Mọi đăng nhập của profile này sẽ bị xóa." + (used.isEmpty ? "" : " Các project \(used.joined(separator: ", ")) sẽ không còn profile và lại thấy MCP dùng chung."))
        }
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.willHide)) { _ in
            naming = nil
            adding = nil
            removing = nil
        }
    }
}

private struct ProfileCard: View {
    @Environment(AppStore.self) private var store
    var profile: Mcp.Profile
    var mcp: Mcp
    var add: () -> Void
    var rename: () -> Void
    var remove: () -> Void

    var body: some View {
        let busy = store.isRunning(.mcp(.removeProfile(profile.id)))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                ProfileMark(profile: profile, color: McpText.color(profile, in: mcp), size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(profile.name).font(.headline).lineLimit(1)
                    Text(McpText.usage(of: profile, in: mcp)).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                if busy { ProgressView().controlSize(.small) }
                AccountMenu(name: profile.name, help: "Đổi tên, xóa") {
                    Button("Đổi tên…", systemImage: "pencil", action: rename)
                    Divider()
                    Button("Xóa…", systemImage: "trash", role: .destructive, action: remove)
                }
            }
            .padding(14)
            ForEach(profile.servers) { server in
                Divider().padding(.leading, 62)
                ServerRow(server: server, profile: profile)
            }
            Divider().padding(.leading, profile.servers.isEmpty ? 0 : 62)
            Button(action: add) {
                Label("Thêm kết nối…", systemImage: "plus").frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .padding(14)
        }
        .background(.primary.opacity(0.045), in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.07)) }
        .disabled(busy)
    }
}

private struct ServerRow: View {
    @Environment(AppStore.self) private var store
    var server: Mcp.Server
    var profile: Mcp.Profile
    @State private var removing = false

    var body: some View {
        let service = McpText.service(server)
        let connected = server.state == "ok"
        HStack(spacing: 10) {
            Image(systemName: service.symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(connected ? AnyShapeStyle(service.color.gradient) : AnyShapeStyle(.gray.opacity(0.6)), in: .rect(cornerRadius: 8))
                .padding(.horizontal, 3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(McpText.title(server, in: profile)).fontWeight(.medium).lineLimit(1)
                Text(McpText.detail(server, now: store.now))
                    .font(.callout)
                    .foregroundStyle(server.state == "failed" ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .help("\(server.name), \(server.url)")
            .accessibilityElement(children: .combine)
            .layoutPriority(1)
            Spacer(minLength: 0)
            action(connected)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .confirmationDialog("Xóa \(server.name)?", isPresented: $removing) {
            Button("Ngắt và xóa", role: .destructive) { Task { await store.changeShowingError(.removeServer(server.name)) } }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text(server.service == "github" ? "Lệnh gh vẫn đăng nhập như cũ." : "Đăng nhập của kết nối này cũng bị xóa. Muốn dùng lại thì phải đăng nhập lại.")
        }
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.willHide)) { _ in removing = false }
    }

    @ViewBuilder private func action(_ connected: Bool) -> some View {
        if store.isRunning(.mcp(.signIn(server.name))) {
            ProgressView().controlSize(.small).accessibilityLabel("Đang chờ trình duyệt")
            Button("Hủy") { store.cancelSignIn() }.accessibilityLabel("Hủy đăng nhập \(server.name)").help("Đang chờ bạn đăng nhập trong trình duyệt")
        } else if store.isRunning(.mcp(.check(server.name))) || store.isRunning(.mcp(.removeServer(server.name))) {
            ProgressView().controlSize(.small)
        } else {
            if connected {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
            } else if server.service == "github" || server.state == "failed" {
                Button("Kiểm tra") { Task { await store.changeShowingError(.check(server.name)) } }.accessibilityLabel("Kiểm tra \(server.name)")
            } else {
                Button("Kết nối…") { Task { await store.signIn(server.name) } }
                    .accessibilityLabel("Kết nối \(server.name)")
                    .disabled(store.isSigningIn)
                    .help("Mở trang đăng nhập. Hãy chọn đúng tài khoản của client này.")
            }
            AccountMenu(name: server.name, help: "Kiểm tra, đăng nhập lại, xóa") {
                Button("Kiểm tra kết nối", systemImage: "bolt.horizontal") { Task { await store.changeShowingError(.check(server.name)) } }
                if server.service != "github" {
                    Button("Đăng nhập lại…", systemImage: "person.crop.circle.badge.checkmark") { Task { await store.signIn(server.name) } }.disabled(store.isSigningIn)
                }
                Divider()
                Button("Ngắt và xóa…", systemImage: "trash", role: .destructive) { removing = true }
            }
        }
    }
}

/// What Claude Code shows in every project, hidden from projects with a profile unless switched on.
private struct SharedServers: View {
    @Environment(AppStore.self) private var store
    var mcp: Mcp

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Dùng chung cho mọi project").font(.headline).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                row("Connector của claude.ai", symbol: "cloud", isOn: mcp.connectors, change: { .connectors($0) })
                ForEach(mcp.everywhere) { server in
                    Divider().padding(.leading, 48)
                    row(server.name, symbol: "globe", isOn: server.shared, change: { .share(server.name, $0) })
                }
            }
            .background(.primary.opacity(0.045), in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.07)) }
            Text("Đây là MCP đã cài sẵn trong Claude Code. Trong project có profile, chỉ những cái đang bật mới hiện. Project không có profile thì vẫn thấy tất cả.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ title: String, symbol: String, isOn: Bool, change: @escaping (Bool) -> McpChange) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: { on in Task { await store.changeShowingError(change(on)) } })) {
            Label { Text(title).lineLimit(1) } icon: { Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 22) }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(store.isRunning(.mcp(change(!isOn))))
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}
