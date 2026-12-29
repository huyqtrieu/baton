public struct Mcp: Codable, Equatable, Sendable {
    /// Whether the connectors of claude.ai stay visible in projects with a profile.
    public var connectors: Bool
    public var profiles: [Profile]
    public var projects: [Project]
    /// What Claude Code itself shows in every project.
    public var everywhere: [Everywhere]

    public init(connectors: Bool = false, profiles: [Profile] = [], projects: [Project] = [], everywhere: [Everywhere] = []) {
        self.connectors = connectors
        self.profiles = profiles
        self.projects = projects
        self.everywhere = everywhere
    }

    public struct Profile: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var servers: [Server]

        public init(id: String, name: String, servers: [Server] = []) {
            self.id = id
            self.name = name
            self.servers = servers
        }
    }

    public struct Server: Codable, Equatable, Identifiable, Sendable {
        /// Unique on this Mac.
        public var name: String
        /// "jira", "github", "notion" or "custom".
        public var service: String
        public var url: String
        /// "host/login" of `gh`, for GitHub only.
        public var account: String
        /// "ok", "sign_in", "failed", or empty when it was never checked.
        public var state: String
        /// When `state` was found out, 0 for never.
        public var checkedMs: Int64

        public var id: String { name }

        enum CodingKeys: String, CodingKey {
            case name, service, url, account, state
            case checkedMs = "checked_ms"
        }

        public init(name: String, service: String, url: String, account: String = "", state: String = "", checkedMs: Int64 = 0) {
            self.name = name
            self.service = service
            self.url = url
            self.account = account
            self.state = state
            self.checkedMs = checkedMs
        }
    }

    public struct Project: Codable, Equatable, Identifiable, Sendable {
        public var path: String
        public var profile: String

        public var id: String { path }

        public init(path: String, profile: String) {
            self.path = path
            self.profile = profile
        }
    }

    public struct Everywhere: Codable, Equatable, Identifiable, Sendable {
        public var name: String
        public var shared: Bool

        public var id: String { name }

        public init(name: String, shared: Bool) {
            self.name = name
            self.shared = shared
        }
    }
}

/// Everything the app may change about MCP. Profiles are named by id, servers by name.
public enum McpChange: Hashable, Sendable {
    case addProfile(String)
    case renameProfile(String, to: String)
    case removeProfile(String)
    case addServer(profile: String, service: String, name: String, url: String, account: String)
    /// Opens the browser and lasts until the user is done there.
    case signIn(String)
    case check(String)
    case removeServer(String)
    case setProject(String, profile: String)
    case clearProject(String)
    case share(String, Bool)
    case connectors(Bool)
}
