import BatonKit
import SwiftUI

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
                    Label("You need a profile first", systemImage: "folder.badge.gearshape")
                } description: {
                    Text("Create an MCP profile for the client, then choose the folder that uses it.")
                } actions: {
                    Button("Open MCP profiles", action: openProfiles).buttonStyle(.borderedProminent)
                }
            } else {
                Form {
                    Section {
                        if mcp.projects.isEmpty {
                            LabeledContent("Choose the client's folder, so that Claude uses the right MCP there.") { Button("Add folder…") { picking = true } }
                        }
                        ForEach(mcp.projects) { ProjectRow(project: $0, mcp: mcp) }
                    } footer: {
                        Text("Applies to all subfolders and worktrees, in sessions you open from now on.").frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let status = store.status { ShellSection(state: status.shell) }
                }
                .formStyle(.grouped)
            }
        }
        .toolbar {
            Button("Add folder", systemImage: "plus") { picking = true }
                .help("Add folder (⌘N)").keyboardShortcut("n").disabled(mcp.profiles.isEmpty)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
            guard case .success(let folder) = result else { return }
            if mcp.profiles.count == 1 { assign(folder, to: mcp.profiles[0]) } else { picked = folder }
        }
        .confirmationDialog(
            "Which profile should \(picked?.lastPathComponent ?? "this folder") use?", isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }), presenting: picked
        ) { folder in
            ForEach(mcp.profiles) { profile in Button(profile.name) { assign(folder, to: profile) } }
            Button("Cancel", role: .cancel) {}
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
            Picker("Profile of \(URL(filePath: project.path).lastPathComponent)", selection: Binding(get: { project.profile }, set: { id in
                Task { await store.changeShowingError(.setProject(project.path, profile: id)) }
            })) {
                ForEach(mcp.profiles) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(store.isMoving(project))
            Button("Remove from the list", systemImage: "minus.circle") { Task { await store.changeShowingError(.clearProject(project.path)) } }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Remove from the list. The folder is not deleted.")
                .accessibilityLabel("Remove \(URL(filePath: project.path).lastPathComponent) from the list")
                .disabled(store.isMoving(project))
        }
        .padding(.vertical, 4)
    }
}
