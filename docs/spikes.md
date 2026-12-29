# Spike results

Environment: macOS 27.2.1 arm64, Blood 0.0.25, Claude Code 2.1.358. The spike code lived outside the repo and has been discarded. "The plan" is the design in docs/design/accounts.md.

| ID | Question | Result | Decision |
|---|---|---|---|
| 0 | Is Blood 0.0.25 the official release? | `.archive-sha256` matches `SHA256SUMS.txt` | Use the copy already in `~/.blood` |
| S1 | Does a long-lived token return `rate_limits`? | **Yes**, both `five_hour` and `seven_day`, with separate figures for each account. Not available before the first reply of each launch | Use tokens; no need for a full sign-in for each account |
| S1 | Invalid token | `StopFailure` hook, with `last_assistant_message` containing `401 Invalid bearer token` | Use it to report a broken token; check the `sk-ant-oat01-` prefix when adding |
| S2 | Can `--settings` attach a status line and hooks to a single session? | Yes. The status line replaces the user's own; `BATON_SESSION` reaches the hooks and the status line | As planned |
| S2 | Busy and idle signals | `UserPromptSubmit` means busy. `Stop` when a turn ends. Pressing Esc: only `Interrupt`, no `Stop` | As planned |
| S2 | `/clear` | `SessionEnd` (`reason: clear`), then `SessionStart` (`source: clear`), with a new `session_id` | `on_start` updates `claude_id` |
| S2 | Claude version | The `version` field in the status line JSON | Use it for `claude_version` |
| S2 | Not tried | `StopFailure`, `/compact`, denying a permission, a `Stop` hook that blocks stopping, background tasks (`Stop` has a `background_tasks` field) | Not tested with real Claude |
| S3 | Resuming on another account | **Silent, no prompts**; Claude remembers the earlier content. Token to main after a normal exit and after SIGTERM; main to token after a normal exit | Moving a running session is feasible |
| S3 | Resuming after the first turn failed with a 401, and after SIGTERM during the first turn | Both pass; the earlier prompt is kept, the partial reply is lost | Tell the user to send the last prompt again |
| S3 | Not tried | API key (no key to test with yet), token to token | Try when a key is available |
| S4 | Can Blood start, stop and reopen Claude in the same terminal? | Pass: SIGTERM, reopen with `--resume`, and Claude still remembers the earlier content | Use `spawn_io`; no sh script needed |
| S4 | Signals | Ctrl-C does not kill the parent process. SIGTERM to the parent: Claude stops, exit code 143. Ctrl-Z then `fg`: both stop and continue | As planned |
| S4 | Not tried | Closing the window (SIGHUP), SIGKILL on Claude, resizing the window | SIGHUP and SIGKILL have end-to-end tests with a fake `claude`; window resizing has not been tried |
| S6 | Can commands run by Claude read the Keychain? | **Yes, without any prompt.** `security -i` over stdin can write; a missing item returns code 44 | Accepted by the user (2026-12-28) |
| S6 | Can commands run by Claude see `CLAUDE_CODE_OAUTH_TOKEN` in the environment? | No, Claude Code already hides this variable | As planned |
| S7 | Can quota be queried without opening a session? | **Yes.** `claude -p "/usage"` with the main account: 0 tokens, 0 USD; reset times are printed according to the `TZ` variable. Every reply from `claude -p --output-format stream-json --verbose` has a `rate_limit_event` with `unifiedWindows`; a short prompt with haiku costs about 0.00006 USD | `baton refresh` |
| S7 | Not tried | A real long-lived token: Claude Code states that this token only has the `user:inference` scope, so `/usage` probably does not work. Asking with a short prompt has only been tried with the main account and a fake `claude` | Try when a token is available |

## Notes for Blood developers

- `IoChild` is a linear type: it must be consumed on every branch. A pattern that works: an inner function takes `mut child` and returns the result, and the outer function calls `child.close_exit()` before handling it.
- `try f()` can wrap only **one** error type into a `Result`; for several types use `let x: Option<T> = try f()`.
- `while true` is not treated as never ending: use a result variable.
- `std.json.encode` needs a `Vec` and does not accept fixed-size arrays; a `[...]` literal must be annotated with the type `Vec<T>`.
- Untrusted folders: Claude asks first, and the default is "No, exit".
