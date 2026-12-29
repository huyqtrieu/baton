import BatonKit
import SwiftUI

enum McpText {
    enum Service: String, CaseIterable, Identifiable {
        case jira, github, notion, custom

        var id: Self { self }

        var title: String {
            switch self {
            case .jira: "Jira"
            case .github: "GitHub"
            case .notion: "Notion"
            case .custom: "Custom"
            }
        }

        var symbol: String {
            switch self {
            case .jira: "checkmark.square"
            case .github: "arrow.triangle.branch"
            case .notion: "doc.text"
            case .custom: "puzzlepiece.extension"
            }
        }

        var color: Color {
            switch self {
            case .jira: .blue
            case .github: .indigo
            case .notion: Color(white: 0.38)
            case .custom: .teal
            }
        }
    }

    static func service(_ server: Mcp.Server) -> Service { Service(rawValue: server.service) ?? .custom }

    /// The service, or the name of the connection where the service does not tell it from another one.
    static func title(_ server: Mcp.Server, in profile: Mcp.Profile) -> String {
        let service = service(server)
        let isAlone = profile.servers.filter { $0.service == server.service }.count == 1
        return service != .custom && isAlone ? service.title : server.name
    }

    /// For GitHub only the sign-in of `gh` is known, not whether GitHub's MCP server takes it.
    static func detail(_ server: Mcp.Server, now: Date) -> String {
        let age = server.checkedMs > 0 ? ", checked \(TimeText().ago(server.checked, now: now))" : ""
        return switch server.state {
        case "ok": (server.service == "github" ? "gh is signed in to \(server.account)" : "Connected") + age
        case "sign_in": server.service == "github" ? "gh is not signed in to \(server.account)" : "Not signed in"
        case "failed": "Could not connect. Look at the network and the address" + age
        default: server.account.isEmpty ? "Not connected" : server.account
        }
    }

    static func projects(of profile: Mcp.Profile, in mcp: Mcp) -> [String] {
        mcp.projects.filter { $0.profile == profile.id }.map { URL(filePath: $0.path).lastPathComponent }
    }

    static func usage(of profile: Mcp.Profile, in mcp: Mcp) -> String {
        let names = projects(of: profile, in: mcp)
        return names.isEmpty ? "Not used by any project yet" : "Used in \(names.joined(separator: ", "))"
    }

    static func color(_ profile: Mcp.Profile, in mcp: Mcp) -> Color {
        let colors: [Color] = [.blue, .orange, .green, .purple, .pink, .teal]
        return colors[(mcp.profiles.firstIndex { $0.id == profile.id } ?? 0) % colors.count]
    }

    /// From the last word, because names such as "Client A" and "Client B" start alike.
    static func letter(_ profile: Mcp.Profile) -> String {
        (profile.name.split(separator: " ").last ?? "?").prefix(1).uppercased()
    }
}

extension Mcp.Server {
    var checked: Date { Date(timeIntervalSince1970: TimeInterval(checkedMs) / 1000) }
}

struct ProfileMark: View {
    var profile: Mcp.Profile
    var color: Color
    var size: CGFloat

    var body: some View {
        Text(McpText.letter(profile))
            .font(.system(size: size * 0.45, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: .circle)
            .accessibilityHidden(true)
    }
}
