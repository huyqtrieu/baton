# Roadmap

## Designed, not built yet

| Item | Status |
|---|---|
| MCP profiles: Slack, Gmail, Jira API tokens, MCP servers started by a command | The first version has Jira, GitHub, Notion and custom URLs: [design](design/mcp-profiles.md) |
| Moving a running session to another account | [Draft](design/moving-sessions.md). Resuming between the main account and a token has been tried and works |
| Estimating API cost | Not started |
| Commands to go back to the previous version and to uninstall | Done by hand for now, following the README |

## New ideas

Researched on the web on 28 December 2026; none of the tools has been tried.

Source labels:
- **[DOC]**: stated in Anthropic's official documentation.
- **[USER]**: said by users or by authors of other tools, not verified by anyone.
- **[INF]**: inferred by the author of this document.

### Ideas, ordered by value

| # | Feature | Problem it solves | Evidence | Approach | Effort | Risks, terms |
|---|---|---|---|---|---|---|
| 1 | **"Waiting for you" list** in the menu bar: which sessions are waiting for a permission, waiting for an answer, or done; click to open the right place | With many sessions open, you cannot tell which one is waiting | [USER] [#36885](https://github.com/anthropics/claude-code/issues/36885): you have to check each session yourself; closed as "not planned". [USER] [Post on dev.to](https://dev.to/anjalisinggh/how-i-get-notified-when-claude-code-finishes-and-which-session-it-was-a8h): a session stops at a permission prompt and nobody notices. [claude-status](https://github.com/gmr/claude-status) already does the status part and jumping to the window | [DOC] `claude agents --json --all` returns `status`, `waitingFor`, `cwd`, `name`, `sessionId` ([agent-view](https://code.claude.com/docs/en/agent-view)). [DOC] The `Notification` hook has the types `permission_prompt`, `idle_prompt`, `agent_needs_input`, `agent_completed` ([hooks](https://code.claude.com/docs/en/hooks)). [INF] Use hooks for immediate alerts and the JSON command to cross-check | Medium | Agent view is still a preview and may change. Hooks must be added to settings: ask first, keep existing hooks, and be able to remove them cleanly. Claude Code 2.1.353 already puts the session name in notifications ([changelog](https://code.claude.com/docs/en/changelog)), so the value is in the combined list, not in single notifications |
| 2 | **Keeping session history**: warn about sessions that are about to be deleted, adjust the retention period, save copies of important sessions | Claude Code deletes session transcripts after 30 days | [DOC] The default is 30 days ([claude-directory](https://code.claude.com/docs/en/claude-directory)). [USER] [#99817](https://github.com/anthropics/claude-code/issues/99817) (open): 76 of 97 sessions lost. [USER] [#82084](https://github.com/anthropics/claude-code/issues/82084): about 3 months lost, closed as a duplicate | [DOC] Read and edit `cleanupPeriodDays` in `settings.json`; transcripts are at `projects/<project>/<session>.jsonl` ([sessions](https://code.claude.com/docs/en/sessions)). [INF] Handle each config directory separately; copy whole files without parsing their contents | Small | Transcripts may contain source code and secrets: store them only on this machine, with a delete button. Long retention uses disk space. Sessions already deleted cannot be recovered |
| 3 | **Session health**: context %, whether the cache is warm or cold, estimated cost; a reminder before reopening or moving a heavy session | Long sessions silently use up quota | [USER] [#99568](https://github.com/anthropics/claude-code/issues/99568): a session holding about 780k tokens, weekly quota from 41% to 92% in one day; asks to show context per session. [USER] [#41930](https://github.com/anthropics/claude-code/issues/41930) (85 👍): complaints about the cache and `--resume`; Anthropic says it is fixed | [DOC] The status line receives `context_window.*`, `prompt_cache.warm`, `expires_at`, `cost.total_cost_usd`, `rate_limits` ([statusline](https://code.claude.com/docs/en/statusline)). [DOC] Once the cache expires, the next turn has to process the whole input again ([prompt-caching](https://code.claude.com/docs/en/prompt-caching)). [INF] Baton adds a wrapper command: write the JSON to a file, then call the existing status line | Medium | Must not break an existing status line. Cost is only an estimate, not a bill. Data exists only when the session shows a status line |
| 4 | **Default account per folder**: assigned by the user, for example company projects use the company account | Opening a session with the wrong account | [USER] [#113091](https://github.com/anthropics/claude-code/issues/113091) (open, 30 November 2026): switching by hand is error-prone. The CCS documentation also lists using the wrong account as a common mistake ([CCS](https://docs.ccs.kaitran.ca/providers/oauth/claude)) | [DOC] One `CLAUDE_CONFIG_DIR` per account ([authentication](https://code.claude.com/docs/en/authentication)). [INF] Combine it with the per-folder MCP profiles | Small to medium | Must be a fixed rule set by the user. No switching based on quota, and no suggesting another account when quota runs out |
| 5 | **Sign-in status**: expiry date, sign-in type, what this account cannot do | Sessions fail because a sign-in expired; MCP or Remote Control does not work and the reason is unclear | [DOC] A `setup-token` token is valid for one year, cannot be used for Remote Control and cannot get claude.ai connectors ([authentication](https://code.claude.com/docs/en/authentication)) | [DOC] `claude auth status` has `loginExpiresAt` ([cli-reference](https://code.claude.com/docs/en/cli-reference)). [INF] Baton already remembers when a long-lived token was created | Small | Do not show the token. Gmail, Slack and Notion through claude.ai connectors will not work with a token; MCP servers configured on the machine still work |
| 6 | **Usage by project, session and account** | You know how much is left but not what used it | [USER] [ccusage #2742](https://github.com/ccusage/ccusage/issues/2742): asks for grouping by project in weekly/monthly reports. [USER] [Usage-Monitor #158](https://github.com/Maciek-roboblog/Claude-Code-Usage-Monitor/issues/158): reading session files gives wrong figures when a session is reopened | [DOC] OpenTelemetry sends tokens, estimated cost, `session.id`, `user.account_uuid` to the local machine ([monitoring-usage](https://code.claude.com/docs/en/monitoring-usage)). [INF] Match `session.id` with the folder Baton already knows | Large | Off by default, and do not record prompt contents. Counts only from when it is turned on. `/usage` already breaks usage down by skill, subagent and MCP ([costs](https://code.claude.com/docs/en/costs)); do not redo that |
| 7 | **Worktree cleanup**: list them, their size, and whether they have uncommitted work | Old worktrees take up disk space | [USER] [#26725](https://github.com/anthropics/claude-code/issues/26725) (open, 36 👍): one person counted 287 worktrees, 54 GB. [USER] [#63087](https://github.com/anthropics/claude-code/issues/63087): 27 worktrees, 80 GB | [DOC] Locations and cleanup rules are in [worktrees](https://code.claude.com/docs/en/worktrees). [INF] Use `git worktree list` and `git worktree remove`, never force removal | Medium | Work is easily lost: files ignored by git, such as `.env`, do not count as changes. Newer versions already clean up more on their own |
| 8 | **Sessions waiting for quota**: which sessions stopped because quota ran out, and when they will run again | You cannot tell which sessions will continue by themselves | [DOC] Claude Code already continues by itself after the quota resets, up to 3 times in a row ([interactive-mode](https://code.claude.com/docs/en/interactive-mode)) | [DOC] The `StopFailure` hook with type `rate_limit`, and the `quota_auto_resume_*` types ([hooks](https://code.claude.com/docs/en/hooks)). Baton only displays | Small | No automatic rerun and no suggestion to switch accounts. Best merged into idea 1 |

### Do first

1. **"Waiting for you" list.** Useful every day, fits the menu bar, and has an official JSON command. What sets Baton apart is combining sessions from several accounts: each `CLAUDE_CONFIG_DIR` is a separate group of background sessions [DOC].
2. **Keeping session history.** The least work of the three, and it prevents losing data that cannot be recovered. With several config directories, the setting has to be changed in several places and is easy to miss [INF].
3. **Session health.** Answers "why is my quota dropping so fast". It is also needed for moving sessions to another account: the cache probably does not follow the account, so the first turn after the move would read the whole history again [INF, needs measuring].

Idea 5 is small. Baton already shows how many days a long-lived token has left.

### Rejected ideas

- **Switching subscriptions automatically when quota runs out, or pooling quota across accounts:** goes against Baton's limits. CCS has a mode that rotates between accounts ([CCS](https://github.com/kaitranntt/ccs)); Baton should not follow it.
- **Continuing automatically when quota resets:** Claude Code already does this [DOC].
- **Control from a phone:** Remote Control already does this ([remote-control](https://code.claude.com/docs/en/remote-control)).
- **Managing multiple agents, viewing diffs, merging:** too large, and overlaps with agent view, Claude Desktop and [Conductor](https://www.conductor.build/).
- **Session search on its own:** `/resume` can already search and widen to all projects ([sessions](https://code.claude.com/docs/en/sessions)). May be reconsidered once idea 2 exists.
- **Calculating quota from the JSONL files:** the documentation says this format is internal and changes between versions ([sessions](https://code.claude.com/docs/en/sessions)).
- **Adding other providers (Codex, GLM...):** often requested in [CCS](https://github.com/kaitranntt/ccs/issues). Baton can already show Codex and Antigravity quota; opening their sessions or switching their accounts is still ruled out.

## To review in the current Baton

- **Terms on tokens.** The [legal page](https://code.claude.com/docs/en/legal-and-compliance) says: "developers may not collect, store, or intermediate Claude.ai credentials or session tokens". Baton stores tokens from `setup-token`. Using it yourself with your own accounts may be different from distributing it to others, but this is not settled. Ask Anthropic before releasing. A lower-risk direction [INF]: let Claude Code sign in and keep the credentials itself in each `CLAUDE_CONFIG_DIR`.
- **Ultra plan.** [DOC] Verified Ultra accounts have no 5-hour limit; Max and Ultra have an additional weekly limit just for Fable ([Help Center](https://support.claude.com/en/articles/11145838-using-claude-code-with-your-pro-or-max-plan)). Baton must cope with a missing 5-hour window.

## Not verified

- Whether `claude agents --json` lists interactive sessions in other terminals. The documentation has an `interactive` value, but also says such sessions do not appear in agent view until they are sent to the background. Try this before building idea 1; if they are not listed, rely on hooks.
- The specific fields of the `Notification`, `StopFailure` and `SessionEnd` hooks, and the exact meaning of `quota_auto_resume_*`: that part of the page was cut off when it was fetched.
- Only versions 2.1.347 to 2.1.358 of the changelog could be read.
- Reddit discussions could not be read. Most complaints come from GitHub, so they lean towards people who hit bugs. For the other tools' issue pages, only the lists were read, except for the issues linked individually above.