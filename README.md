<p align="center"><img src="docs/images/icon.png" width="112" alt="Baton icon"></p>
<h1 align="center">Baton</h1>
<p align="center">Manage several Claude accounts on macOS: see what is left of each quota, pick the account for new sessions, and get a warning before it runs out. Give each project the MCP servers of its own client.</p>

![The accounts screen, with sample data](docs/images/accounts.png)

Baton is a SwiftUI app and a `baton` command written in [Blood](https://github.com/anomalyco/blood). Both run on your Mac; there is no server.

## Features

- **Several accounts:** the account signed in to Claude Code, long-lived tokens and API keys.
- **Quota left** in the 5-hour and 7-day windows, in the main window and in the menu bar.
- **Switch with one click.** It applies to sessions you open afterwards; running sessions keep their account.
- **Warnings** when a quota falls below the level you set.
- **MCP servers per client.** Each folder uses a profile with its own Jira, GitHub, Notion or custom servers, and Claude only sees those. Nothing is added to the repo.
- **Works with the `claude` you already type** in Warp, iTerm, Terminal and Orca.
- **Quota of other tools:** Antigravity and Codex plans signed in on this Mac show up by themselves; a tool without a signed-in plan stays hidden. Baton only shows them and never switches their accounts.
- **Notices when another Claude account signs in**, and never mixes the numbers of two accounts.
- **Refreshes quota** every 5 minutes while the app runs. Choose 1 to 60 minutes, or turn it off.
- **API key as a fallback** for new sessions when the quota is almost gone. Off by default because it costs money. Baton never switches to another subscription on its own.
- **Connection test** as soon as you add a token or API key, and whenever you want.
- **Lives in the menu bar.** Closing the window or pressing ⌘Q removes the Dock icon, and Baton keeps watching. It can open when you log in to the Mac. To quit completely, use the power button in the menu bar panel or ⌥⌘Q.
- **Secrets stay in the Keychain.** The app shows only their prefix and last 3 characters, and asks macOS to keep the entry form out of screenshots.

## Install

You need macOS 26, Xcode with Swift 6.2, [Claude Code](https://code.claude.com/docs) and Blood 0.0.25.

```sh
make install        # build, copy Baton.app to /Applications and open it
make install-cli    # only the baton command, in ~/.local/bin
```

On its first start the app installs the `baton` command and adds a marked block to the end of the `.zshrc` that zsh reads, so that `claude` goes through Baton. It tells you so and offers a button to undo it. Once you turn it off, the app does not turn it on again.

The app is signed to run on the Mac that built it. It is not ready to be handed to other people.

Every version of the command has its own folder in `~/.local/share/baton/versions`, so an update does not disturb running sessions. The app always links the version it brings along, so to go back, install the earlier app.

## Set up MCP servers for a client

1. In **MCP profiles**, create a profile for the client and add its connections. Your browser opens to sign in; pick the account of that client.
2. In **Projects**, choose the client's folder and its profile. Subfolders and Git worktrees follow it.
3. Open a new `claude` session in that folder.

GitHub uses an account that is already signed in to the `gh` command.

## Command line

```sh
claude setup-token                      # create a long-lived token for the account to add
baton account add "Client A" --token    # paste the token; it is not shown
baton account add API --api-key
baton account test "Client A"           # check that the token works
baton account list                      # quota left in each account
baton use "Client A"                    # the account for new sessions
baton run                               # open Claude; takes every option of claude
baton refresh --now                     # ask for new quota numbers now
baton refresh-every 5                   # the app asks every 5 minutes; 0 turns it off
baton warn-at 10                        # warn at 10% left
baton auto on --at 5                    # new sessions use the API key at 5% left; costs money
baton mcp profile-add "Client A"        # the connections of one client
baton mcp add "Client A" jira           # or github, notion, custom
baton mcp login jira-client-a           # open the sign-in page
baton project set ~/work/a "Client A"   # use that profile in this folder
baton shell on                          # send claude through Baton; off undoes it
baton doctor                            # when something looks wrong
```

While `baton shell` is off, open sessions with `~/.local/bin/baton run`. Only zsh is supported.

## Good to know

**Quota**

- Baton only sees sessions that go through it. Their quota updates after each answer, and on the schedule while the app runs.
- Asking for the quota is free for the main account. For a long-lived token each look costs one very short question, and Baton only asks while a 5-hour window is open, so that it never starts one. API keys are never asked.
- Antigravity's quota comes from `agy -p "/usage"` and Codex's from `codex app-server`. Baton does not read the credentials of either tool. Codex with an API key has no quota.
- After an update of Claude Code, the automatic use of an API key pauses, because Baton has not been tested with that version. Continue with `baton auto accept` or in the settings.

**Sessions**

- `baton run` refuses to start when a setting or environment variable would override the account.
- `shell-init` removes an alias named `claude`, so options in that alias no longer apply.
- **Orca** works in its terminals and in its chat once you restart it. Keep Orca's Claude account at "System default". See the [Orca notes](docs/design/mcp-profiles.md#orca).
- Long-lived tokens can not use claude.ai connectors or Remote Control.

**MCP**

- In a folder with a profile, the MCP servers of Claude Code itself and the claude.ai connectors are hidden, except those you turn on in **MCP profiles**. Servers from plugins and from the repo's `.mcp.json` stay visible.
- For GitHub, a green check means that `gh` is signed in, not that GitHub's MCP server has accepted the token.

**Privacy**

- Programs that run as you, including commands Claude runs, can read the tokens in your Keychain.
- The email addresses of your plans stay on this Mac, in `~/.local/state/baton`.
- This is a personal project, not a product of Anthropic. [Anthropic's terms](https://code.claude.com/docs/en/legal-and-compliance) limit how third-party tools may hold Claude.ai tokens. Read them before you use or share Baton.

## Development

```sh
make check      # type check and lint the Blood code
make test       # every test: Blood, end to end, Swift
```

| Folder | Contents |
|---|---|
| `core/` | The core and the `baton` command, in Blood |
| `app/` | The SwiftUI app: `BatonKit` calls the core, `Baton` is the interface |
| `scripts/` | Build the app, install, draw the icon |
| `docs/` | The documents below |

- [Architecture](docs/architecture.md): the parts, the folders, the data and the rules that must hold
- [Contract between the app and the core](docs/app-contract.md)
- [What was tested with Claude Code](docs/spikes.md)
- [Roadmap](docs/roadmap.md)
- Design: [accounts](docs/design/accounts.md), [MCP per project](docs/design/mcp-profiles.md), [quota of several tools](docs/design/quota-tracking.md), [moving a running session](docs/design/moving-sessions.md) (draft)

## Uninstall

In the app, open **Settings** and choose **Uninstall…**. Baton removes its block from `.zshrc`, the `baton` command and the login item, then moves itself to the Trash. You choose whether the accounts, with their tokens and MCP sign-ins, are deleted too.

You can also just delete the app in Finder. About 20 seconds after you open the next terminal, or end a session, the `baton` command sees that the app is gone and removes the setup by itself. It never deletes accounts and tokens on its own; to delete those, use the button before you delete the app.

Without the app, or from a script:

```sh
baton uninstall          # remove the setup, keep the accounts
baton uninstall --all    # also delete accounts, tokens and MCP sign-ins
```

A session that is still running keeps the files it needs until it ends. If you install Baton again, it sets itself up as it did the first time.
