# Contract between Baton.app and the `baton` core

The app runs the `baton` binary with an argument list, not through a shell. Exit code `0` means success. For any other code, stderr is one sentence in English, and the app shows it unchanged.

| Command | Purpose |
|---|---|
| `baton status --json` | Prints the status. Sample: `app/Tests/BatonKitTests/Fixtures/status.json` |
| `baton use ID` | Selects an account |
| `baton account add NAME --token --stdin [--created YYYY-MM-DD]` | Adds a token, reading the secret from stdin |
| `baton account add NAME --api-key --stdin` | Adds an API key |
| `baton account token ID --stdin` | Replaces a token or key |
| `baton account test ID` | Sends a very short prompt through Claude with that account. Can take up to 60 seconds |
| `baton account rename ID NAME`, `baton account remove ID` | Renames, removes |
| `baton warn-at N` | Warning threshold, 1 to 50 |
| `baton refresh [--now]` | Asks Claude for the quota of accounts that are due; `--now` does not wait until they are due. Every run also checks who is signed in to Claude, Antigravity and Codex. Can take a few seconds per account |
| `baton forget TOOL EMAIL` | Removes a plan that is no longer signed in from `logins` |
| `baton refresh-every N` | Minutes between two checks, 0 to 60. The app calls `refresh` itself, following `refresh_min` |
| `baton auto stop` | Stops using the API key this time; stays on for next time |
| `baton auto accept VERSION` | Allows automatic switching with a Claude Code version that has not been tested |
| `baton auto on [--at N]`, `baton auto off` | Uses the API key automatically for new sessions |
| `baton mcp profile-add NAME`, `profile-rename ID NAME`, `profile-remove ID` | Creates, renames, removes a profile. Removing signs out of every connection, which can take a few seconds each |
| `baton mcp add ID SERVICE [--name=…] [--url=…] [--account=…]` | Adds a connection: `jira`, `github`, `notion`, `custom` |
| `baton mcp login NAME` | Opens the browser and waits up to 5 minutes. Send `SIGTERM` to cancel |
| `baton mcp check NAME`, `baton mcp remove NAME` | Checks; signs out and removes |
| `baton mcp share NAME [--off]`, `baton mcp connectors [--off]` | Whether existing MCP servers and claude.ai connectors appear in projects with a profile |
| `baton mcp gh-accounts` | Prints a JSON array of `"host/name"` with the `gh` accounts that work with MCP. Fails when `gh` is missing or too old |
| `baton shell on`, `baton shell off` | Installs the `baton` command and adds or removes the block in `~/.zshrc` |
| `baton shell sync` | Called by the app when it opens: updates the `baton` command if it was ever installed, and never replaces a newer version |
| `baton uninstall [--all]` | Removes the block, the command and the installed versions; `--all` also deletes accounts, tokens and MCP sign-ins, and fails while sessions are running. The app must not call the core afterwards, because that creates its folders again |
| `baton shell leave` | Called by the command itself, in the background, when every copy of the app that ran `shell on` or `shell sync` is gone: removes the setup and keeps the accounts |
| `baton project set FOLDER ID`, `baton project clear FOLDER` | Assigns, clears a profile |

- `mcp.profiles[].servers[].state` is `ok`, `sign_in`, `failed`, or empty when not checked yet. It is the last result, from `checked_ms`, not the live state. For GitHub, `ok` only means that `gh` is signed in.
- `shell` is `on`, `off`, or `manual` when the user added the `baton shell-init` line themselves. `shell_chosen` is `false` when nobody has ever turned it on or off; only then does the app turn it on by itself.
- `mcp.everywhere` lists the MCP servers Claude Code shows in every project; `shared` says whether projects with a profile can see them.
- A name starting with `-` must come after `--`, along with every other positional argument: `baton account add --token --stdin -- -name`.
- If `version` is greater than `1`, the app says it needs an update and does not guess.
- `fallback` has `to` and `until` when new sessions are temporarily using an API key instead of `active`. The app must show this clearly.
- `logins` lists the plans that are (`current`) or were signed in. An empty `email` means there is no plan, and `problem` says why; the app hides these rows, except for Claude. In `limits`, `minutes` of 0 means the window length is unknown, and `resets_at` of 0 means the window has not started. The signed-in `claude` row is the `main` account; its quota is in `accounts`.
- `paused_claude` is the untested Claude Code version that is keeping automatic switching paused. The app shows this and lets the user choose to continue.
- A missing field means there is no value: `fallback`, `paused_claude`, `days_left`, `quota`, `five_hour`, `seven_day`.
- The status changes when a file changes in `state_dir` or `~/.config/baton`. The app watches these two directories and calls `status` again; it does not read the files inside.
- Secrets travel only over stdin, in one direction. The core returns only the last 3 characters.
