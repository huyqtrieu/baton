# MCP profiles per project

Status (2026-12-28): first version, for sessions opened in a terminal (Warp, iTerm, Terminal). It replaces the "install into each repo" approach in the [account design, section 4.6](accounts.md).

## Purpose
Each client has its own Jira, GitHub and Notion. When you open Claude in a client's folder, you see only that client's MCP servers, and nothing has to be installed in the repo.

## Concepts
- **Profile**: the set of connections for one client. Each connection has a name that is unique on the machine, such as `jira-client-a`.
- **Project**: a folder and its profile. It applies to every subfolder; the longest matching folder wins. A worktree stored elsewhere still follows its main repo.
- **Shared**: MCP servers already installed for every project in Claude Code. In a project with a profile they are hidden unless marked as shared.

## How it works
1. `baton run` finds the profile for the current folder, then adds `--mcp-config` with the profile's connections. This holds only names and addresses, no secrets.
2. The session's `--settings` also gets `deniedMcpServers` for the MCP servers that are not shared, and `disableClaudeAiConnectors`. No Claude Code configuration file is changed. If the list of MCP servers cannot be read, the session is not opened, so that another client's MCP servers are never exposed.
3. Sign-in uses `claude mcp login` in a folder of Baton's own. Claude Code keeps the sign-in in the Keychain by name and address, so it can be reused in every project and with every account.
4. GitHub needs no extra sign-in: Claude calls `baton mcp header NAME` when it connects, and that command gets the token with `gh auth token`. Baton does not store the token.

A project without a profile runs as before, with nothing hidden.

## Alternatives considered
| Approach | Why not |
|---|---|
| Install MCP servers into each repo (`local`) | New repos have to be scanned for, and changing a profile means uninstalling and reinstalling in every repo |
| `--strict-mcp-config` | Also turns off the repo's `.mcp.json` and MCP servers from plugins; keeping shared MCP servers would mean copying their configuration, possibly with secrets |
| One `CLAUDE_CONFIG_DIR` per client | Also splits settings, history and sign-ins |

## Limits
- Only affects sessions opened through `baton run`, the `claude` function in zsh, or the wrapper command described under [Orca](#orca).
- MCP servers from plugins and from `.mcp.json` in the repo are still visible.
- Slack, Gmail, Jira API tokens and MCP servers that run as a command are not supported yet.
- Changing a profile only affects sessions opened afterwards.

## Orca

Based on the source code of [stablyai/orca](https://github.com/stablyai/orca) at commit `65039e67` (2026-12-27).

- **Orca terminal sessions** type the command into the user's login shell, and Orca only defines its own `claude` function when there is none. The function from `baton shell-init` is therefore used, except when the workspace is waiting for its setup script to finish.
- **Orca Chat** runs Claude through the Agent SDK, not through the zsh function. Orca asks the login shell for its `PATH` (`zsh -ilc`) and takes the first `claude` it finds, so the block in `~/.zshrc` puts Baton's wrapper command at the front of `PATH`. Nothing has to be changed in Orca.
- Orca has its own list of MCP servers, which can be selected per repo, and it allows two connections with the same address. It does not hide MCP servers in `~/.claude.json`.
- The "Move to Orca" button removes the MCP server from Claude Code's configuration, so Warp and iTerm lose it.

### Wrapper command

`~/.local/share/baton/bin/claude` is a small script created by `baton shell on`. It passes sessions to `baton run`; `claude auth`, `mcp`, `--version` and the other management commands go straight to Claude Code. Its folder comes first in `PATH`. Baton and the script leave that folder out when they look for the real Claude Code, so that they do not call themselves.

- The caller's `--settings` is merged with Baton's: lists are joined, and for any other conflict Baton's value wins. The merged result is kept in a `0600` file and deleted when the session ends, because anyone can see command-line arguments. If the caller's settings contain `apiKeyHelper` or a sign-in variable, Baton refuses to open the session.
- If the caller passes `--strict-mcp-config`, Baton does not add the profile's MCP servers.
- A session without a terminal prints no lines from Baton, and does not count as proof that an API key works, because Claude does not ask before using the key in that case.
- Claude does not run the status line without a terminal, so the quota of a chat session is only updated on the schedule.

- The Agent SDK has a new way to send settings over stdin (`settingsDelivery: 'initialize'`), which Claude does not allow together with `--settings`. Orca does not use it yet. When Baton meets it, it refuses to open the session and says why, because without `--settings` it could not hide other clients' MCP servers.

Tested on 2026-12-28 with Agent SDK 0.3.346, the version Orca uses, and the real Claude Code 2.1.358: MCP servers from the profile and from Orca both appear, shared MCP servers are hidden, and closing the chat leaves no process behind. Not yet tested in the Orca app.

Leave Orca's account at "System default". Orca's own accounts use a different `CLAUDE_CONFIG_DIR`, which gets mixed up with Baton's choice.
