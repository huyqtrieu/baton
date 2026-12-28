import AppKit
import BatonKit
import SwiftUI

/// Which profile each folder uses.
struct ProjectsView: View {
    @Environment(AppStore.self) private var store
    var mcp: Mcp
    var openProfiles: () -> Void

    @State private var picking = false
    @State private var picked: URL?

    var body: some View {
        Group {
            if mcp.profiles.isEmpty {
                ContentUnavailableView {
                    Label("Cần một profile trước", systemImage: "folder.badge.gearshape")
                } description: {
                    Text("Tạo profile MCP cho client, rồi chọn thư mục dùng profile đó.")
                } actions: {
                    Button("Mở Profile MCP", action: openProfiles).buttonStyle(.borderedProminent)
                }
            } else {
                Form {
                    Section {
                        if mcp.projects.isEmpty {
                            LabeledContent("Chọn thư mục của client để Claude dùng đúng MCP ở đó.") { Button("Thêm thư mục…") { picking = true } }
                        }
                        ForEach(mcp.projects) { ProjectRow(project: $0, mcp: mcp) }
                    } footer: {
                        Text("Áp dụng cho mọi thư mục con và worktree, từ phiên mở sau đó.").frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ShellSection()
                }
                .formStyle(.grouped)
            }
        }
        .toolbar {
            Button("Thêm thư mục", systemImage: "plus") { picking = true }
                .help("Thêm thư mục (⌘N)").keyboardShortcut("n").disabled(mcp.profiles.isEmpty)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
            guard case .success(let folder) = result else { return }
            if mcp.profiles.count == 1 { assign(folder, to: mcp.profiles[0]) } else { picked = folder }
        }
        .confirmationDialog(
            "\(picked?.lastPathComponent ?? "Thư mục") dùng profile nào?", isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }), presenting: picked
        ) { folder in
            ForEach(mcp.profiles) { profile in Button(profile.name) { assign(folder, to: profile) } }
            Button("Hủy", role: .cancel) {}
        }
        .onReceive(NotificationCenter.default.publisher(for: AppDelegate.willHide)) { _ in
            picking = false
            picked = nil
        }
    }

    private func assign(_ folder: URL, to profile: Mcp.Profile) {
        Task { await store.changeShowingError(.setProject(folder.path(percentEncoded: false), profile: profile.id)) }
    }
}

private struct ProjectRow: View {
    @Environment(AppStore.self) private var store
    var project: Mcp.Project
    var mcp: Mcp

    var body: some View {
        let profile = mcp.profiles.first { $0.id == project.profile }
        HStack(spacing: 14) {
            Image(systemName: "folder.fill").font(.title2).foregroundStyle(profile.map { McpText.color($0, in: mcp) } ?? .gray).frame(width: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(URL(filePath: project.path).lastPathComponent).fontWeight(.semibold)
                Text((project.path as NSString).abbreviatingWithTildeInPath).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(project.path)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 12)
            Picker("Profile của \(URL(filePath: project.path).lastPathComponent)", selection: Binding(get: { project.profile }, set: { id in
                Task { await store.changeShowingError(.setProject(project.path, profile: id)) }
            })) {
                ForEach(mcp.profiles) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .fixedSize()
            Button("Bỏ khỏi danh sách", systemImage: "minus.circle") { Task { await store.changeShowingError(.clearProject(project.path)) } }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Bỏ khỏi danh sách. Thư mục không bị xóa.")
                .disabled(store.isRunning(.mcp(.clearProject(project.path))))
        }
        .padding(.vertical, 4)
    }
}

/// How sessions in a terminal get here at all.
private struct ShellSection: View {
    @State private var copied = false

    var body: some View {
        Section("Trong Warp, iTerm và Terminal") {
            LabeledContent {
                Button(copied ? "Đã chép" : "Chép", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(McpText.shellLine, forType: .string)
                    copied = true
                }
            } label: {
                Text(McpText.shellLine).monospaced().textSelection(.enabled)
                Text("Thêm dòng này vào ~/.zshrc để gõ claude như cũ. Hoặc mở phiên bằng baton run.")
            }
        }
    }
}
