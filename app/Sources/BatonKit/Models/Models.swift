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
    public var events: [Event]
    public var stateDir: String

    public init(
        version: Int = 1, active: String, backupKey: String = "", thresholdLeft: Int = 10, autoLeft: Int = 5,
        autoSwitch: Bool = false, refreshMin: Int = 5, fallback: Fallback? = nil, pausedClaude: String? = nil, accounts: [Account], sessions: [Session] = [], events: [Event] = [], stateDir: String = ""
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
        self.events = events
        self.stateDir = stateDir
    }

    enum CodingKeys: String, CodingKey {
        case version, active, fallback, accounts, sessions, events
        case backupKey = "backup_key"
        case thresholdLeft = "threshold_left"
        case autoLeft = "auto_left"
        case autoSwitch = "auto_switch"
        case refreshMin = "refresh_min"
        case pausedClaude = "paused_claude"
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
    public var id: String
    public var name: String
    public var kind: AccountKind
    /// The last 3 characters of the secret; empty for the main login.
    public var tail: String
    public var proven: Bool
    /// A sentence in Vietnamese, or empty.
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
