import BatonKit
import SwiftUI

/// What the app says about MCP servers and projects.
enum McpText {
    enum Service: String, CaseIterable, Identifiable {
        case jira, github, notion, custom

        var id: Self { self }

        var title: String {
            switch self {
            case .jira: "Jira"
            case .github: "GitHub"
            case .notion: "Notion"
            case .custom: "Tùy chỉnh"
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

    /// The service, or the name the user gave without the part Baton added.
    static func title(_ server: Mcp.Server) -> String {
        let service = service(server)
        return service == .custom ? URL(string: server.url)?.host() ?? server.name : service.title
    }

    static func detail(_ server: Mcp.Server) -> String {
        switch server.state {
        case "ok": server.account.isEmpty ? "Đã kết nối" : server.account
        case "sign_in": server.service == "github" ? "gh chưa đăng nhập \(server.account)" : "Chưa đăng nhập"
        case "failed": "Lỗi kết nối"
        default: server.account.isEmpty ? "Chưa kết nối" : server.account
        }
    }

    /// The names of the projects that use the profile, for a card and for the question before deleting.
    static func projects(of profile: Mcp.Profile, in mcp: Mcp) -> [String] {
        mcp.projects.filter { $0.profile == profile.id }.map { URL(filePath: $0.path).lastPathComponent }
    }

    static func usage(of profile: Mcp.Profile, in mcp: Mcp) -> String {
        let names = projects(of: profile, in: mcp)
        return names.isEmpty ? "Chưa có project nào dùng" : "Dùng ở \(names.joined(separator: ", "))"
    }

    /// One steady color for each profile.
    static func color(_ profile: Mcp.Profile, in mcp: Mcp) -> Color {
        let colors: [Color] = [.blue, .orange, .green, .purple, .pink, .teal]
        return colors[(mcp.profiles.firstIndex { $0.id == profile.id } ?? 0) % colors.count]
    }

    /// From the last word, because names such as "Client A" and "Client B" start alike.
    static func letter(_ profile: Mcp.Profile) -> String {
        (profile.name.split(separator: " ").last ?? "?").prefix(1).uppercased()
    }

    static let shellLine = #"eval "$(baton shell-init)""#
}

/// The letter of a profile on its color.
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
