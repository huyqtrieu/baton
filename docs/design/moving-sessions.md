# Moving a running session (version C): DRAFT, not implemented

This must be rewritten before any work starts. The S3 results are in [spikes.md](../spikes.md) and came out as *silent*. Version B (warnings, API key for new sessions) is built. The task numbers and e2e case counts below belong to the old plan; the `.blood` files now live in `core/src/` and the end-to-end tests in `core/tests/e2e/`.

## To resolve in the rewrite (from two review rounds)

1. **Separate consent.** Moving running sessions needs its own switch, `auto_running` (`baton auto on --running`). It is not applied automatically to people who already turned on automatic switching in version B.
2. **Only move sessions whose hooks work:** `started_generation == generation`. Otherwise refuse, even with `--now`. `--bare` and `--safe-mode` turn hooks off, so they are blocked. The "go back to the old account" rule only applies right after a move.
3. **Never lose the conversation.** Once there is a first prompt (`UserPromptSubmit`), the session must be resumed by id, even if that turn failed or was interrupted with Esc. `fresh` only when `SessionStart` reports `source == "clear"`; `/resume` inside a session is not `fresh`.
4. **Non-blocking dialog.** `ask_start`, `ask_poll` and `ask_close` are needed, so that the dialog can be closed when the user sends a new prompt and `baton run` keeps receiving signals.
5. **One question per account.** A shared, locked `Offer` record; Cancel beats the timeout; check again under the same lock that increments `generation`.
6. **Late hooks** from the old process must be ignored by means of `BATON_GENERATION`.
7. Add to `Session`: `generation`, `started_generation`, `resume_from`, `pending`, `switch_state`, `ask_deadline_ms`, `last_error`; add the type `Switch`. `return_at` is reused from Task 9.
8. S3 must also test resuming after a failed first turn and after SIGTERM during the first turn.


### Task 10: Move a running session

Only if S3 is *silent* or *asks*.

**Files:**
- Create: `resume.blood`
- Modify: `supervise.blood`, `main.blood`, `tests/bin/claude`, `tests/e2e.sh`
- Test: `resume_tests.blood`, `supervise_tests.blood`

**Interfaces:**
- Consumes: Tasks 3 to 7
- Produces:
  - `enum ResumeFrom { Id { id: str }, Original, Fresh }`, `fn resume_from(s: Session) -> ResumeFrom`
  - `@derive(Eq) enum ResumeArgs { Ready { args: Vec<str> }, Blocked { flag: str } }`, `fn resume_args(l: LaunchPlan, from: ResumeFrom) -> ResumeArgs`
  - `@derive(Eq) enum Step { Keep, Drop, Ask, Restart { to: str } }`, `fn next_step(s: Session, c: Config, declined: bool, now_ms: i64) -> Step`
  - `fn request_switch(session: str, to: str, force: bool)` (`auto: false`, `until: 0`; `force` sets `busy = false`), `fn cancel_switch(session: str)`

- [ ] **Step 1: Write the argument tests**

```blood
fn plan_of(user: Vec<str>) -> LaunchPlan { LaunchPlan { user, injected: ["--strict-mcp-config"], settings: "{}" } }

test "a resumed session keeps every restriction and drops the prompt" {
    let l = plan_of(["fix the bug", "--continue", "--dangerously-skip-permissions", "--disallowedTools", "Bash(git push *)", "Write", "--model=opus"])
    assert resume_args(l, .Id { id: "id9" }) == .Ready { args: ["--settings", "{}", "--strict-mcp-config", "--resume", "id9", "--dangerously-skip-permissions", "--disallowedTools", "Bash(git push *)", "Write", "--model=opus"] }
}

test "the original choice is kept before the first turn and dropped after a clear" {
    let l = plan_of(["--resume", "old", "hello"])
    assert resume_args(l, .Original) == .Ready { args: ["--settings", "{}", "--strict-mcp-config", "--resume", "old"] }
    assert resume_args(l, .Fresh) == .Ready { args: ["--settings", "{}", "--strict-mcp-config"] }
}

test "unknown and session creating flags block the switch" {
    assert resume_args(plan_of(["--brand-new"]), .Fresh) == .Blocked { flag: "--brand-new" }
    assert resume_args(plan_of(["--worktree", "fix"]), .Id { id: "id9" }) == .Blocked { flag: "--worktree" }
}
```

- [ ] **Step 2: Write the decision tests:** `"a manual switch waits only for the turn"`; `"a busy session is kept"`; `"no pending keeps"`; `"a target that no longer exists is dropped"`.
- [ ] **Step 3: Add the e2e cases.** The fake `claude` calls `hook start` when it opens, unless `FAKE_REFUSE` is set; `FAKE_REFUSE=<code>:<seconds>` refuses only the **first reopen**. (12) `baton use` has not reopened a running session after 2 seconds; `baton switch` does, with `--resume`, `gen=2` and the same `baton` pid. (13) An immediate refusal with code 1, and a refusal after 6 seconds with code 0: both go back to the old account with `gen=3`, print the reason and record an event. (14) A late hook from `gen=1` does not change the new account's quota.
- [ ] **Step 4: Run.** Run: `blood test resume_tests.blood supervise_tests.blood; sh tests/e2e.sh`. Expected: FAIL.
- [ ] **Step 5: Write `resume.blood`.** The flag table in `contract.blood` is copied from `claude --help`: `<x>` takes one value, `<x...>` takes every value up to the next flag, `[x]` may be empty, and the rest take no value; the form `--flag=value` is understood. Always drop the prompt. Flags that choose a session (`-c`, `--continue`, `-r`, `--resume`, `--session-id`, `--fork-session`) are kept only for `Original`. Block the move on unknown flags and on `--worktree`, `--tmux`, `--from-pr`, `--teleport`, `--bg`, `--cloud`. Keep every other flag.
- [ ] **Step 6: Write the reopening part of `run`.**
  - Before stopping: get the new token and compute `resume_args`; if either fails, drop `pending`, report the reason and keep the old session.
  - Under one hold of the lock: read the session again, make sure it is still idle and still has `pending`, increment `generation`, change `account`, clear `pending`. Only then send SIGTERM and wait 5 seconds; past that, `abort` and restore the terminal.
  - **Move complete** means `started_generation == generation`. If the session exits before that, with any code and after any length of time, reopen it with the old account exactly once, with `switch_state = "failed"` and the reason in `last_error`.
  - `Drop` clears `pending` under the lock. `is_print` never moves. A session whose `profile_rev` differs from the current one does not move (plan 3).
- [ ] **Step 7: Add the commands.**

  | Command | What it does |
  |---|---|
  | `baton sessions` | Short id, folder, account, `answering` or `idle`, pending move |
  | `baton switch SESSION NAME` | Moves when the turn is done, with a reminder that half-typed text will be lost. `--now` is for a stuck session: ask for confirmation, then move at once |
  | `baton use NAME --move-running` | Changes the account and also moves the sessions running on the old account |
  | `baton cancel SESSION` | Cancels the pending move |

- [ ] **Step 8: Run again.** Expected: `14 passed`. Commit `feat: move a running session to another account`

### Task 11: Move running sessions automatically

Only if S3 is *silent*.

**Files:**
- Modify: `auto.blood`, `supervise.blood`, `hook.blood`, `tests/e2e.sh`
- Test: `auto_tests.blood`, `supervise_tests.blood`

**Interfaces:**
- Consumes: `fallback_target`, `Notify.ask` (Task 9); `next_step`, `request_switch` (Task 10)
- Produces: `fn schedule_auto(session: str, sw: Switch, now_s: i64)`

- [ ] **Step 1: Write the tests**
  - `"every session on the account is scheduled, even after the alert was sent"`
  - `"a live pending switch is not replaced"`; `"an expired automatic switch can be scheduled again in the next window"`
  - `"auto asks once the session is idle"` is `Ask`; while busy it is `Keep`
  - `"auto is dropped when quota has reset, auto is off, or the user declined"` is `Drop` for all three
  - `"turning auto off clears pending automatic switches and keeps manual ones"`
  - `"cancel declines for every session on that account until reset"`; `"cancelling a manual switch declines nothing"`
  - `"the reset reminder is sent once"`; `"a manual switch clears the reminder"`
- [ ] **Step 2: Run.** Run: `blood test auto_tests.blood supervise_tests.blood`. Expected: FAIL.
- [ ] **Step 3: Write the code.**  - `Ask`: set `switch_state = "asking"` and `ask_deadline_ms` to the moment the session became idle plus 30 seconds, then ask `Switch to <key>?` / `<account> has N% left. This session will use an API key and cost money. Half-typed text will be lost.`, with the buttons `Cancel` (default) and `Switch now`. A timeout counts as consent. If the user sends a new prompt, close the dialog and wait for the next turn.
  - Set `return_to` and `return_at` only after the **move is complete**. When this version is on, one question covers both the running session and new sessions; do not ask twice.
  - Past `return_at`: clear `return_to` and `return_at` under the lock, then send `Quota of <account> has reset` / `This session still uses the API key. Switch back: baton switch <session> <account>`.
- [ ] **Step 4: Add the e2e cases.** (15) Timeout: the session is reopened with `ANTHROPIC_API_KEY`. (16) `Cancel` in session one: session two does not move either, and there is no override. (17) The reopen is refused: back to the old account, with no override.
- [ ] **Step 5: Run.** Run: `blood test; sh tests/e2e.sh`. Expected: PASS, `17 passed`. Commit `feat: move running sessions to an api key automatically`

### Task 12: Acceptance of version C

**Files:**
- Modify: `README.md`

- [ ] **Step 1:** `blood test && blood check && blood lint && blood build -o bin/baton && sh tests/e2e.sh`. Expected: no errors, and a case count that matches the tasks done (`17 passed` when complete).
- [ ] **Step 2: With the user, on real accounts:** move a session to another token and then to an API key, checking the conversation history and `/status`; press `Cancel` in the dialog; turn automatic switching off and make sure new sessions do not use the key.
- [ ] **Step 3:** Update `README.md`, commit `docs: describe switching`, tell the user.
