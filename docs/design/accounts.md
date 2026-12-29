# Claude Accounts: design

Status (2026-12-28): accounts, quota, warnings, API key for new sessions and the native app are built. MCP by profile exists in a first version that works differently from section 4.6: see [MCP per project](mcp-profiles.md). Not built yet: switching running sessions (part of 4.4 and 4.5), API cost estimates. What actually runs today is described in [architecture](../architecture.md); this document keeps the reasons and the remaining work.

**[User]**: the user said it or decided it. **[Proposed]**: the author's decision, open to change.

## 1. Purpose
**[User]** A developer pays for several Claude accounts under different emails: 1 account signed in to Claude Code, several long-lived tokens (`claude setup-token`) and 1 API key. They need a native macOS app (SwiftUI/AppKit interface, no web), with a core written in Blood, to add several accounts and use them, get a warning when quota is nearly used up, switch accounts, and manage Jira, GitHub, Gmail, Slack, Notion and custom MCP servers for each client.

**[User]** It does not matter which Claude account is used for which project. For MCP, however, each project uses one profile.

Success: one look at one screen shows which account is in use and how much quota is left; switching accounts takes one click; MCP still works after the switch.

## 2. Scope
Included: account list; one account "in use"; opening Claude with that account; 5-hour and 7-day quota; warnings; manual switching; automatic switching to an API key; switch history; MCP profiles and assigning a profile to a project.

Not in the first version: tying a Claude account to a project, creating tokens automatically, a built-in MCP marketplace to search and install from, syncing between machines, App Store, Windows and Linux.

Must never happen:
- **[User]** Switching accounts affects a running session without the user's consent.
- A project of one client sees the Jira, Gmail or Slack of another client.
- The app rotates between subscriptions on its own. Automatic switching goes **only** to an API key; moving to another subscription always takes a click from the user.
- A token, key or secret ends up in a file, a log or a command-line argument, or is sent back from the core to the interface.
- The app spends API money when the user has not turned on automatic switching.
- The app changes `~/.claude/settings.json` or the main account's login.

## 3. Options considered
| Option | Pros | Cons |
|---|---|---|
| **1. Blood core, SwiftUI/AppKit app** (chosen) | A real macOS app: Liquid Glass, menu bar, system notifications and shortcuts; no server needed | Two languages; needs Xcode to build |
| 1b. Blood core, web interface running locally | Quick to build with HTML | Opens in a browser, the server must be protected; the user ruled it out on 2026-12-28 |
| 2. Blood core, its own window with `pkg/ui` | Feels like a real app | Unknown whether it can reach the desired look |
| 3. Proxy that swaps the token on each request | Switches silently, no need to reopen the session | The token passes through a middle layer; ruled out |
| 4. One `CLAUDE_CONFIG_DIR` per account, with a full login | Documented by Anthropic, most likely has quota | Settings, history and MCP are separate for each account. This is the fallback if tokens do not return quota |
| 5. Use CCS for accounts | Already available: multiple accounts, quota, dashboard | No sign of MCP profiles by project; automatic account switching goes through a proxy. This is the fallback if option 4 does not work either |

**[User]** Option 1: the interface is a native SwiftUI/AppKit app, no web. **[Proposed]** All rules live in the Blood core; the app only displays and calls the core.

## 4. Parts
`Baton.app` (SwiftUI) and an executable named `baton` (Blood) that ships inside the app **[Proposed]**:

| Command | Purpose |
|---|---|
| `baton` | Opens `Baton.app` |
| `baton status --json` | Command for the app: accounts, quota, sessions and settings in one read |
| `baton run [claude arguments]` | Runs Claude in the current folder with the account in use |
| `baton mcp-header <name>` | Internal command that lets Claude Code get the Jira or GitHub token when it connects |
| `baton mcp-exec <name>` | Internal command that runs a custom MCP server with its secret variables |
| `baton hook <type>` | Internal command that lets Claude Code report quota and state |

### 4.1 Data
- `~/.config/baton/config.json`: accounts (id, name, type, token creation date, last 3 characters), the account in use, the backup API key, thresholds, the automatic switching toggle.
- `~/.config/baton/mcp.json`: MCP profiles, projects and their chosen profile.
- `~/.local/state/baton/`: quota of each account, running sessions, switch history.
- Tokens and keys: Keychain, named `baton-<account>`, written with `security -i` through stdin.
- Files are written to a temporary file and then renamed, with mode 0600. Files carry a version number; when the version is newer than expected, the file is only read, never written.
- Only `baton run` performs a switch. The app and other commands only record a request.
- Installed copies are kept by version in `~/.local/share/baton`, with rollback to the previous version, uninstall and `baton doctor`.

### 4.2 `baton run`
1. Check whether the user's Claude settings and those of the current folder contain `apiKeyHelper` or login variables in `env`. If so, do not open Claude and name the file, to avoid using the wrong account.
2. Remove `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN` and `CLAUDE_CODE_OAUTH_TOKEN` from the environment. A long-lived token sets `CLAUDE_CODE_OAUTH_TOKEN`; an API key sets `ANTHROPIC_API_KEY`; the main account sets nothing. Refuse to open when the environment has a variable that changes the address or the provider, such as `ANTHROPIC_BASE_URL`, because the token could be sent somewhere else.
3. Run `claude` as a child process that shares the terminal, with `--settings` to attach the status line and hooks to this session only.
4. When a switch is requested and the session is idle: stop Claude, then run it again with the new account and `--resume <session id>` in the same window. Keep all permission limits of the old session; if there is an unknown flag, do not switch. If the session cannot be reopened, go back to the old account and say so.
5. When the user quits Claude, quit too and return the same exit code.

### 4.3 `baton hook`
- **Status line:** save `rate_limits` and `session_id`, then run the user's existing status line script with the same input and print its output.
- **Busy/idle:** `UserPromptSubmit` means busy, `Stop` means idle, `Interrupt` (Esc pressed) means idle, `StopFailure` means idle with an error and never counts as "the key works".
- An error in a hook must not break the Claude session.

### 4.4 Switching accounts
**[Proposed]** Done in two steps: first switch the account for new sessions; switching running sessions is a separate plan, once a spike shows that Claude Code allows it.
- **[User]** Clicking "Use" only changes the account for sessions opened **afterwards**. Running sessions keep the old account.
- If sessions are running, the app asks: "Switch all N sessions" or "Use for new sessions only". Closing the dialog means new sessions only.
- A session being switched always waits for the current turn to finish. The dialog says in advance that text being typed will be lost and background commands may stop.
- Several sessions can run at the same time with different accounts.

### 4.5 Warnings and automatic switching
- The **warning** threshold defaults to 10% left. The separate **automatic switching** threshold defaults to 5% left and cannot be higher than the warning threshold. Warnings cover both the 5-hour and 7-day windows; each window warns once until it resets. macOS notifications are sent from the hook, so they still work when the app is closed.
- **Automatic switching is off by default** and follows only the **5-hour** window. When on, it has two levels: (1) **newly opened** sessions use the backup API key until the reset time; (2) **running** sessions also switch after finishing their turn, with a separate toggle, off by default, only if a spike shows that Claude Code allows it smoothly. The 7-day window only warns, because automatic switching could cost money for many days in a row. **[Proposed]**
- If the user picks an account while the question is open, that choice wins.
- Level (2): when the session is **idle**, show a 30-second dialog with Cancel and Switch now, stating clearly that it will cost money and lose the text being typed. If the user sends another request, wait for the new turn to finish. Cancel applies to all sessions of that account until the reset.
- If quota resets before the switch happens, do not switch. Turning off automatic switching, or picking an account, ends every temporary replacement immediately.
- When quota resets, remind sessions that still use the API key and offer to switch back.
- Automatic switching is temporary: newly opened sessions use the API key until the reset time, then go back to the old account. Running sessions are not switched back.
- Several API keys: choose one backup key; the default is the first key. With no key, the toggle is locked and the reason is shown.

### 4.6 MCP by profile
> This is the original plan. What was built passes the servers to each session at launch and adds nothing to the repo: see [MCP per project](mcp-profiles.md).

**[User]** Manage Jira, GitHub, Gmail, Slack, Notion and custom MCP servers such as Google Chrome; with several clients, each project uses its own set.

- A **profile** is one client's set of connections: at most one Jira, one GitHub, one Gmail, one Slack and one Notion, plus any number of custom MCP servers. For example "Client A", "Personal".
- A **project** is a folder on the machine that uses **one** profile, or none. Several projects can share a profile.
- **Shared** means MCP servers that every project sees, for example a personal Notion.
- MCP profiles are independent of Claude accounts: switching accounts does not change MCP, and the other way round.
- Changing a project's profile applies only to Claude sessions opened afterwards. An old session that still holds the previous profile cannot switch accounts, because reopening it would load the new profile; the app says so and leaves it to the user to open a new session.
- In a folder that Claude Code does not trust yet, the Jira and GitHub tokens are not loaded. The app shows "Folder needs to be trusted" and does not misreport it as a login error.
- MCP data lives in its own file, `mcp.json`, so account operations never overwrite it.

| MCP | Address | Login |
|---|---|---|
| Jira | `https://mcp.atlassian.com/v2/mcp` | One-click OAuth (default), or an API token if the client's admin has enabled it |
| GitHub | `https://api.githubcopilot.com/mcp`; for ghe.com it is `https://copilot-api.<name>.ghe.com/mcp` | Choose an account already signed in to `gh`. The token is fetched at connection time with `gh auth token --user`; no extra copy is stored. New accounts sign in with `gh auth login --web` |
| Gmail | `https://gmailmcp.googleapis.com/mcp/v1` | OAuth only. The first time needs a Google Cloud project and an OAuth client; Google has no instructions for Claude Code yet |
| Slack | `https://mcp.slack.com/mcp` | One-click OAuth, using the client ID that Slack publishes for Claude Code (`slackapi/slack-mcp-plugin`), port 3118; the workspace may require admin approval |
| Notion | `https://mcp.notion.com/mcp` | OAuth, no preparation needed |
| Google Chrome | Command `npx -y chrome-devtools-mcp@<version> --isolated --no-usage-statistics` | Not needed. Opens a separate Chrome and does not use current tabs or logins |
| Custom | Web address or command entered by the user | OAuth, a token or secret variables stored in Keychain |

**How a Claude session gets its MCP servers**
- The app writes them in advance to Claude Code's configuration (`~/.claude.json`) through the official command. Claude reads them by folder at startup; the app does not have to be open, and no instructions are needed in `CLAUDE.md`.
- Subagents use the MCP servers of the parent session, unless the agent file limits its own tools. Tools other than Claude Code (Codex, Cursor) do not read this configuration.
- Tested with Claude Code 2.1.358 and a temporary configuration: an MCP server installed at the root of a git repo is visible from that repo's subfolders and worktrees, and not from other folders.
- Also tested: when an MCP server is installed in a parent folder that is **not a repo**, its subfolders and the repos inside **do not see it**. So when a project is a parent folder with several repos, the app finds the repos inside and applies the profile to each one.
- Newly cloned repos: `baton run` checks and adds missing MCP servers before opening Claude; the app also rescans when opened. Typing `claude` directly in a repo that has not been scanned gives no profile MCP servers.
- Changing the profile removes the old connections from every repo of the project, then adds the new ones. Only connections created by the app are removed.

How it works:
- Each connection has its own name, for example `jira-client-a`. A profile's connections are installed in the `local` scope of each repo in the project; shared MCP servers use the `user` scope.
- Use only the official commands `claude mcp add`, `add-json`, `login`, `logout`, `remove`. Never edit configuration files directly.
- The **Jira API token** is in Keychain. The configuration uses `headersHelper` to call `baton mcp-header <name>` at connection time, so the token is not in the file.
- **[User]** Clicking connect opens the login page directly. The app runs `claude mcp login <name>` in the background; that command opens the browser itself and receives the result. The app shows a waiting screen with Cancel and Reopen page, and closes it when done.
- Before opening the page, remind the user to choose the client's account, because the browser may be signed in to another client. Afterwards, show the site or email just connected if it can be read; if not, ask the user for a display name.
- Only one login at a time, because Slack uses the fixed port 3118.
- Gmail only: the client secret is entered once in Terminal, where Claude Code asks for it; the app neither receives nor stores it.
- A Jira token is not tied to one site. The app shows the site of each connection and warns when two profiles use the same Jira email.
- The main account's claude.ai connectors are visible in every project, so clients can get mixed up. **[Proposed]** `baton run` turns them off for sessions in a project with a profile; this can be changed in Settings.
- Custom MCP servers run with the user's permissions: show the full command or address for confirmation before adding one. Secret variables are not written to the configuration; the app wraps the command in `baton mcp-exec <name>` to load them from Keychain.
- **Client isolation:** before the first profile is turned on, the app lists the Jira, GitHub, Gmail and Slack servers currently visible in every project and makes the user choose for each one: move it into a profile, or share it on purpose. Until every choice is made, the project shows "Not isolated yet". Isolation is guaranteed only for sessions opened through `baton`.
- **Multiple repos:** show the list of repos found to choose from, progress, and each repo's errors with Retry. Remove all old connections before adding new ones; `baton run` does not open Claude in a repo that is only partly changed. If spike M7 succeeds, use `--mcp-config` at launch instead of installing into each repo.
- An MCP server's secrets are tied to the exact address or command that was confirmed; changing the address or command requires confirming again.
- Order of work: GitHub and Jira first, then Slack, Notion and custom; Gmail last.
- MCP servers already on the machine (for example `notion`) appear under Shared and are left as they are. The app moves one into a profile only when the user agrees.
- Disconnecting a connection or deleting a profile that is in use requires confirmation, with the names of the affected projects.
- If a client blocks the connection, the app shows the error and does not try to get around it.

### 4.7 Interface
**[User]** A native SwiftUI/AppKit app that follows Apple's latest design language and is easy to use. Buttons, lists, the sidebar and pickers use system components.

| Screen | Main purpose |
|---|---|
| Accounts | See the account in use and the quota left, switch accounts |
| Running sessions | Switch the account of a single session |
| Projects | Choose the MCP profile for each folder |
| MCP profiles | Connect each client's Jira, GitHub, Gmail and Slack; add custom MCP servers |
| History | Past switches, made by you or automatically |
| Settings | Warning threshold, automatic switching, claude.ai connectors, light/dark |

- Quota is shown as the amount **left**. The outer ring is 5 hours, the inner ring 7 days. Green when plenty is left, orange at 40% or below, red when it reaches the threshold. Always show the number; never rely on color alone.
- Edge-to-edge sidebar, unified toolbar. Translucent effects are used only for navigation, not for content.
- Light/dark follows macOS, the app can be used from the keyboard, and the reduce motion and reduce transparency settings are respected.
- **[Proposed]** SwiftUI for every screen. AppKit only where SwiftUI cannot do the job, for example window adjustments or the menu bar.
- **[Proposed]** Add a menu bar icon: quota left for the account in use, click to switch accounts.
- **[Proposed]** Require macOS 26 or later, the first version with Liquid Glass.
- Accounts without data say so. Old numbers come with the time they were updated; after the reset time, old numbers are no longer shown.
- Long-lived tokens: ask for the creation date, count 1 year to expiry, remind when 30 days are left.
- Rename an account, replace its token, delete it. The account in use cannot be deleted until another one is chosen.
- API cost is an estimate based on sessions run through the app.

**The app must have:**
- Warnings for every account with a running session, not only the selected one, with the session name.
- Sessions: waiting to switch (with Cancel), stuck mid-turn (with Switch now), switch failed; confirmation before changing a session's account; "Using the API key until 15:40".
- Accounts: Rename, Replace token, Delete; tokens about to expire are highlighted; token rejected.
- Settings: a separate automatic switching threshold. Profiles: add Notion.
- MCP: login needed again, login timed out, waiting for admin approval, wrong account; step-by-step instructions for Gmail.
- State clearly that the selected account applies only to sessions opened through `baton`, with the `baton run` command and how to enable the `claude` function in the shell.
- Keep the keyboard focus position after each action, give dialogs a name, do not read the countdown aloud every second.

### 4.8 How the app talks to the core
**[Proposed]** There is no server and no network port is opened.
- The app runs the `baton` file inside its own bundle, with separate arguments and no shell. Results are read with `--json` and carry a version number; a failed command returns an error code and one sentence in English.
- Tokens and keys go one way only, through the stdin of `baton`, never through arguments. The core returns only the last 3 characters. The app never reads Keychain itself and does not keep a token after sending it.
- The app watches the state folder so it can update as soon as quota or sessions change, then calls `baton status --json` again. The app does not read or write those files itself.
- The app is not sandboxed, because it has to call `claude`, `gh` and `security`. It is signed to run on this machine; distributing it to others needs separate signing and notarization.
- MCP login still opens the Jira, Slack and similar pages in the browser, because that is how these services let users sign in.

## 5. Known limits
- Claude Code reports quota only for a running session, after the first response. An idle account has only its last numbers.
- Only sessions opened through `baton` can be tracked and switched.
- Long-lived tokens have no Remote Control and no claude.ai connectors.
- Quota runs out mid-turn: the session may not report that it is idle; it can still be switched manually, with confirmation.
- **Programs running with your permissions, including commands run by Claude, may be able to read tokens** through the `security` command or the environment. Keychain here protects against leaking into files, not against software running on the machine. Spike S6 measures how far this goes, and the user decides whether to accept it.
- Typing `claude` directly uses the main account, unless the user enables the `baton shell-init` function. Claude opened from an IDE or the desktop app is not managed.
- A real spending cap must be set in Claude Console.
- Blood is still pre-alpha: pin one compiler version.
- Claude Code updates can change hooks or data fields. With an untested version, the automatic part is paused and the user is told.

## 6. To test before building
| Question | If not |
|---|---|
| Do long-lived tokens return `rate_limits`? | Ask the user: warnings would work only for the main account |
| Does `--resume` work when switching accounts and when switching to an API key? | Claude Code has a block on switching accounts on resume (`--allow-account-switch` works only with `--print`). If it asks: manual switching only. If it refuses: drop switching of running sessions, keep switching for new sessions. Ask the user in both cases |
| Does a logged-in MCP server work with every account? | Log in again for each account |
| Do two Jira or two Gmail connections with the same address but different names keep separate logins? | Ask the user: this is the foundation of profiles |
| Can `claude mcp login` run in the background, without Terminal? | Open Terminal for the login step; the browser still opens by itself |
| Does the `gh` token work with GitHub MCP, on both github.com and ghe.com? | Use a personal access token, stored in Keychain |
| Is one login shared by the same MCP name across several repos? | Ask the user: logging in for each repo is not acceptable for a client with many repos |
| Can `headersHelper` get the Jira token from Keychain? | Use OAuth for Jira |
| Can Gmail and Slack log in from Claude Code? | The first version has only Jira and Notion; ask the user about the other two |
| Does Claude ask for confirmation when it first sees an API key? | Guide the user through confirming when the key is added; until that is done, automatic switching cannot be turned on |
| Can `--settings` attach a status line and hooks to a single session? | Ask the user before changing the global settings |
| Can Blood run `claude` in a shared terminal, stop it and reopen it? | Use a small shell script for this part |
| Can the SwiftUI app call the `baton` inside it, read JSON and send a token through stdin? | Ask the user before changing how they connect |

Spike code is thrown away after use. For questions already tested, the results are in [spikes.md](../spikes.md).

## 7. Testing
- Automated, with a fake `claude`: choice of environment variables, running sessions left alone when the account changes, thresholds and warning only once, temporary switch and return, JSON with missing fields, MCP commands called in the right folder with the right profile, no token leaking into files, logs or the JSON returned to the app.
- By hand, with real accounts and MCP servers: the user enters tokens and logs in themselves.

## 8. Left to the builder
How to split modules, internal APIs, how the interface updates, specific Blood libraries, how Terminal is opened (Terminal.app by default).
