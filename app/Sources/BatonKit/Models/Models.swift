import Foundation

/// What `baton status --json` prints. The contract is docs/app-contract.md.
public struct Status: Codable, Equatable, Sendable {
    public var version: Int
    public var active: String
    public var backupKey: String
    public var thresholdLeft: Int
    public var autoLeft: Int
    public var autoSwitch: Bool
    /// Minutes between two looks at the quota while the app is open; 0 is never.
    public var refreshMin: Int
    /// Set while new sessions start on the API key instead of `active`.
    public var fallback: Fallback?
    /// The untested Claude version that keeps automatic use paused.
    public var pausedClaude: String?
    public var accounts: [Account]
    public var sessions: [Session]
    /// The plans signed in to Claude, Antigravity and Codex on this Mac, now or earlier.
    public var logins: [Login]
    public var mcp: Mcp
    /// Whether `claude` in a terminal goes through Baton: "on", "manual" or "off".
    public var shell: String
    /// Whether anyone has ever turned that on or off; until then the app does it at its first start.
    public var shellChosen: Bool
    public var events: [Event]
    public var stateDir: String

    public init(
        version: Int = 1, active: String, backupKey: String = "", thresholdLeft: Int = 10, autoLeft: Int = 5,
        autoSwitch: Bool = false, refreshMin: Int = 5, fallback: Fallback? = nil, pausedClaude: String? = nil, accounts: [Account], sessions: [Session] = [], logins: [Login] = [], mcp: Mcp = Mcp(), shell: String = "off", shellChosen: Bool = false, events: [Event] = [], stateDir: String = ""
    ) {
        self.version = version
        self.active = active
        self.backupKey = backupKey
        self.thresholdLeft = thresholdLeft
        self.autoLeft = autoLeft
        self.autoSwitch = autoSwitch
        self.refreshMin = refreshMin
        self.fallback = fallback
        self.pausedClaude = pausedClaude
        self.accounts = accounts
        self.sessions = sessions
        self.logins = logins
        self.mcp = mcp
        self.shell = shell
        self.shellChosen = shellChosen
        self.events = events
        self.stateDir = stateDir
    }

    enum CodingKeys: String, CodingKey {
        case version, active, fallback, accounts, sessions, logins, mcp, shell, events
        case backupKey = "backup_key"
        case thresholdLeft = "threshold_left"
        case autoLeft = "auto_left"
        case autoSwitch = "auto_switch"
        case refreshMin = "refresh_min"
        case pausedClaude = "paused_claude"
        case shellChosen = "shell_chosen"
        case stateDir = "state_dir"
    }
}

public struct Fallback: Codable, Equatable, Sendable {
    public var to: String
    /// Unix seconds.
    public var until: Int64

    public init(to: String, until: Int64) {
        self.to = to
        self.until = until
    }
}

public enum AccountKind: String, Codable, Sendable {
    case login, token
    case apiKey = "api_key"
}

public struct Account: Codable, Equatable, Identifiable, Sendable {
    /// What the core calls the main login until the user names it.
    public static let mainName = "Main account"

    public var id: String
    public var name: String
    public var kind: AccountKind
    /// The last 3 characters of the secret; empty for the main login.
    public var tail: String
    public var proven: Bool
    /// A sentence in English, or empty.
    public var error: String
    /// Only for long-lived tokens; zero or less means expired.
    public var daysLeft: Int?
    /// Windows that have already reset are left out.
    public var quota: Quota?

    public init(
        id: String, name: String, kind: AccountKind, tail: String = "", proven: Bool = false, error: String = "",
        daysLeft: Int? = nil, quota: Quota? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.tail = tail
        self.proven = proven
        self.error = error
        self.daysLeft = daysLeft
        self.quota = quota
    }

    enum CodingKeys: String, CodingKey {
        case id, name, kind, tail, proven, error, quota
        case daysLeft = "days_left"
    }
}

public struct Quota: Codable, Equatable, Sendable {
    public var fiveHour: Window?
    public var sevenDay: Window?
    public var updatedMs: Int64

    public init(fiveHour: Window?, sevenDay: Window?, updatedMs: Int64) {
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
        self.updatedMs = updatedMs
    }

    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
        case updatedMs = "updated_ms"
    }
}

public struct Window: Codable, Equatable, Sendable {
    /// Percent still left, 0 to 100.
    public var left: Int
    /// Unix seconds.
    public var resetsAt: Int64

    public init(left: Int, resetsAt: Int64) {
        self.left = left
        self.resetsAt = resetsAt
    }

    enum CodingKeys: String, CodingKey {
        case left
        case resetsAt = "resets_at"
    }
}

/// A plan that is, or was, signed in to a tool. It is only shown; no session can be started on it.
public struct Login: Codable, Equatable, Identifiable, Sendable {
    /// "claude", "antigravity", "codex", or a tool this app does not know yet.
    public var tool: String
    /// Empty when nobody is signed in; `problem` then says why.
    public var email: String
    public var current: Bool
    /// A sentence in English, or empty.
    public var problem: String
    /// Windows that have already reset are left out.
    public var limits: [Limit]
    /// 0 when the quota was never read.
    public var updatedMs: Int64

    public var id: String { "\(tool) \(email)" }

    public init(tool: String, email: String, current: Bool, problem: String = "", limits: [Limit] = [], updatedMs: Int64 = 0) {
        self.tool = tool
        self.email = email
        self.current = current
        self.problem = problem
        self.limits = limits
        self.updatedMs = updatedMs
    }

    enum CodingKeys: String, CodingKey {
        case tool, email, current, problem, limits
        case updatedMs = "updated_ms"
    }
}

public struct Limit: Codable, Equatable, Sendable {
    /// The models that share this window, or empty for the whole plan.
    public var group: String
    /// The length of the window, 0 when unknown.
    public var minutes: Int
    /// Percent still left, 0 to 100.
    public var left: Int
    /// Unix seconds, 0 for a window that has not started.
    public var resetsAt: Int64

    public init(group: String = "", minutes: Int, left: Int, resetsAt: Int64) {
        self.group = group
        self.minutes = minutes
        self.left = left
        self.resetsAt = resetsAt
    }

    enum CodingKeys: String, CodingKey {
        case group, minutes, left
        case resetsAt = "resets_at"
    }
}

public struct Session: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var cwd: String
    public var account: String
    public var busy: Bool
    public var idleSinceMs: Int64

    public init(id: String, cwd: String, account: String, busy: Bool, idleSinceMs: Int64) {
        self.id = id
        self.cwd = cwd
        self.account = account
        self.busy = busy
        self.idleSinceMs = idleSinceMs
    }

    enum CodingKeys: String, CodingKey {
        case id, cwd, account, busy
        case idleSinceMs = "idle_since_ms"
    }
}

public struct Event: Codable, Equatable, Sendable {
    public var atMs: Int64
    /// "use", "switch" or "error".
    public var kind: String
    public var session: String
    public var from: String
    public var to: String
    /// "user" or "auto".
    public var cause: String
    public var result: String

    public init(atMs: Int64, kind: String, session: String = "", from: String = "", to: String = "", cause: String = "", result: String = "") {
        self.atMs = atMs
        self.kind = kind
        self.session = session
        self.from = from
        self.to = to
        self.cause = cause
        self.result = result
    }

    enum CodingKeys: String, CodingKey {
        case kind, session, from, to, cause, result
        case atMs = "at_ms"
    }
}
