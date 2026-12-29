# Architecture

This document describes what has been built. What has not been built yet is in the [roadmap](roadmap.md).

```mermaid
flowchart LR
    App["Baton.app (SwiftUI)"] -->|"runs commands, secrets over stdin"| Core["baton (Blood)"]
    Term["Terminal: baton run"] --> Core
    Core -->|"child process"| Claude["Claude Code"]
    Claude -->|"status line and hooks"| Core
    Core --> Files["~/.config/baton\n~/.local/state/baton"]
    Core --> Keychain
    Files -->|"FSEvents"| App
```

All rules live in the core. The app only displays data and calls the core through the [contract](app-contract.md). There is no server and no open network port.

## How a session runs

1. `baton run` checks whether any setting or environment variable overrides the account. If one does, it refuses to start and says where the override is.
2. Baton removes the sign-in variables from the environment, then sets at most one variable for the selected account. The main account needs none.
3. Claude runs as a child process and shares the terminal. `--settings` attaches the status line and hooks to this session only.
4. The status line sends the quota; hooks send the busy, idle or error state. The core writes them to the state directory, then runs the user's existing status line.
5. When the app sees a file change, it calls `baton status --json` again.

Quota is also used in places Baton cannot see, so the app calls `baton refresh` on a schedule. For the main account it asks with `claude -p "/usage"`, which uses no quota. Long-lived tokens cannot use that command, so Baton sends a very short prompt and reads `rate_limit_event`.

## Directory tree

```text
core/                   the core and the baton command (Blood)
├── package.blood
├── src/
│   ├── cli/            parses commands, prints results
│   ├── accounts/       accounts and Keychain
│   ├── quota/          warnings, fallback API key
│   ├── claude/         everything that touches Claude Code
│   ├── mcp/            MCP profiles, projects, sign-in
│   ├── tools/          Antigravity and Codex plans, view only
│   └── state/          data types, reading and writing files
└── tests/e2e/          runs the real command with fakes of claude, security, osascript, gh, agy, codex
app/                    macOS app (SwiftUI)
├── Sources/BatonKit/   calls the core, has no UI
│   ├── Client/         runs commands, watches files
│   ├── Models/         data from status --json
│   └── Mock/           fake core for tests and previews
├── Sources/Baton/
│   ├── App/            startup, shared state, main window
│   ├── Features/       one directory per screen
│   ├── Shared/         components used by several screens
│   └── Preview/        sample data when BATON_PREVIEW=1
└── Tests/
scripts/                build the app, install, draw the icon
docs/
```

Blood tests sit next to the file they check and are named `*_tests.blood`.

## Core source code

| Directory | File | Responsibility |
|---|---|---|
| `cli` | `main` | Parses commands, prints results, turns errors into plain sentences |
| | `status` | Data for `baton status --json` |
| | `shell`, `shell_setup`, `doctor` | The zsh function; installing the command and editing `.zshrc`; self-check |
| | `uninstall` | Undoes the setup, on request or when the app was deleted |
| `accounts` | `account` | Adds, renames, removes and selects accounts, and replaces their secrets |
| | `vault` | Keychain, through the `Vault` service |
| | `probe` | Tests an account with a short prompt |
| `quota` | `refresh` | When to ask for quota again, and for which accounts |
| | `auto` | Fallback API key: when to ask, and how long to use it |
| | `notify` | macOS notifications and dialogs, through the `Notify` service |
| `claude` | `contract` | Everything Baton assumes about Claude Code |
| | `launch` | Environment, arguments, `--settings`, detecting settings that override the account |
| | `supervise` | Runs and monitors the `claude` process |
| | `usage` | Reads quota from `/usage` and from `claude -p` replies |
| | `hook` | Handles the status line and hooks |
| | `identity` | Who is signed in to Claude Code; keeps figures separate when the account changes |
| `mcp` | `model`, `store` | Profiles and projects; reading and writing `mcp.json` |
| | `launch` | Which MCP servers a session in a given folder can see |
| | `login` | Signs in to, checks and removes connections; the `gh` token |
| `tools` | `login` | List of plans that are or were signed in |
| | `agy`, `codex` | Parse each tool's replies |
| | `ask`, `refresh_tools` | Run the tools' commands, store the figures and warn |
| `state` | `model` | Data types and pure rules: quota, thresholds, effective account |
| | `store` | Reads, writes and locks the config and state files |

## Data

| Location | Contents |
|---|---|
| `~/.config/baton/config.json` | Accounts (id, name, kind, creation date, last 3 characters), selected account, thresholds |
| `~/.config/baton/mcp.json` | MCP profiles, projects, shared MCP servers |
| `~/.local/share/baton/` | Versions of the `baton` command, and the `claude` command that comes before Claude Code in PATH |
| `~/.local/state/baton/` | Quota, running sessions, history, plan emails (`logins.json`), MCP check results, which `.zshrc` file is in use and which copies of the app set it up, `--settings` for sessions opened by other programs |
| Keychain | Tokens and API keys |

Files are written to a temporary file and then renamed, with mode `0600`. If `config.json` is corrupt or comes from a newer version, Baton reports an error and does not overwrite it. A corrupt state file is treated as having no data yet.

## Rules that must hold

- Automatic switching may only go to an API key, never to another subscription. It is off by default.
- In a project with a profile, another client's MCP servers must not appear. If Claude Code's MCP list cannot be read, the session does not open.
- Other tools' plans are kept separately in `logins.json` and never become accounts for opening Claude sessions.
- Only run other tools' official commands; never read their credentials.
- One account's figures must not be written to another account: check again who is signed in after getting the figures, and discard figures from sessions opened before the account changed.
- Scheduled quota checks must not use an API key and must not start a new 5-hour window for a token.
- Switching accounts does not affect running sessions.
- When the user picks an account, that choice overrides any automatic fallback.
- When new sessions are using a billed API key, the app must show it clearly.
- Tokens and keys never appear in files, logs, command-line arguments or error messages. The core returns only the last 3 characters.
- Do not modify `~/.claude/settings.json` or touch the main account's sign-in.
- An error in a hook must not break the Claude session.
- An API key counts as usable only after a real session has completed a turn with it.

## Not tested against real systems

Automated tests use fakes of `claude`, `security`, `osascript`, `gh`, `agy` and `codex`. The following have not been tried for real: sessions running on an API key and Claude's first-time confirmation prompt, long-lived tokens through `baton run` and `baton account test`, macOS notifications and dialogs, VoiceOver, a locked Keychain, window resizing, `/compact`, Codex quota with a ChatGPT plan, and actually switching accounts in all three tools.

## Known minor issues

- The menu bar panel opens only with the mouse. The Accessibility press action (AXPress) does not open it, so VoiceOver may not be able to use this panel; the main window offers all the same actions.
- A session opened before a token was replaced may report the old token's result for the account.
- If the status line is cancelled midway, the user's script may keep running for up to 5 more seconds.
- Slow macOS notifications slow down the status line.
- If `SIGTERM` arrives while a token is being entered, the terminal stops showing typed characters. Run `stty echo` to fix it.
- A script that runs in a terminal, starts `baton run` itself and sends only that process a `SIGINT` gets no reaction, because Baton takes it for a Ctrl-C that Claude has already seen. `SIGTERM` works.
