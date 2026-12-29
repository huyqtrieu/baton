# Tracking quota across tools

Status (2026-12-28): approved and built. Not yet tested with a ChatGPT plan in Codex or with a real account change.

## Purpose

Opening the app shows the quota of every plan in use on the machine: Claude, Antigravity (`agy`) and Codex. The user uses each tool for its own kind of work and hands over through files, so automatic switching between them is not needed.

## Decided by the user

- When it opens, the app checks the subscription accounts **signed in on the machine** by itself.
- Tokens and API keys are only checked when the user **adds** them.
- Quota tracking comes first, everything else later.

## Alternatives considered

| Approach | Pros | Cons |
|---|---|---|
| **Ask the signed-in account** (the user's choice) | Nothing to set up; Baton holds no additional tokens | Only one account per tool has fresh numbers |
| A separate folder per account | Every account always has fresh numbers | Each account has to sign in again; agy needs a different `HOME`, which is not official |
| Take the token and call the server directly | Fast | Violates Google's terms; rejected |

## Asking each tool

| Tool | Who is signed in | Quota | Tested |
|---|---|---|---|
| Claude | `claude auth status` | `claude -p "/usage"` | Yes, uses no quota |
| Antigravity | `agy login --status` | `agy -p "/usage" --output-format json` | Yes, 0 tokens |
| Codex | `codex app-server`, `account/read` | `account/rateLimits/read` | Only up to the "ChatGPT sign-in required" answer, because the machine uses an API key |

- Follows the existing quota update schedule, 5 minutes by default. The "Update quota" button asks all of them.
- Only official commands are run. Baton does not read the sign-in files or Keychain items of other tools.
- A tool that is not installed is not shown. One that is installed but not signed in, fails, or is signed in with an API key is hidden as well, because it has no account to show.
- An app opened from Finder has a very short PATH, while `codex` may be in an nvm folder. It must be found just as it is in Terminal.

## Several accounts of one tool

Accounts are identified by email. An account that is no longer signed in stays in the list with the time of its last update. A window that is past its reset time does not show the old number. There is a "Remove from list" button.

## When the user signs in to another account

This applies to all three tools, including the main Claude account.

- Every time the app asks for quota, it also asks for the signed-in email. It asks when the app opens, when the window comes to the front, when "Update quota" is pressed, and on the schedule.
- The email changes from A to B: B becomes the signed-in account and starts with its own numbers. A keeps its last numbers and is marked "No longer signed in". Signing in to A again reuses the same row.
- The email is asked for before and after the quota, except for Codex, which answers both in one run. If the two differ, the result is dropped, so that A's numbers are never written to B.
- The main Claude account also shows its email. It is still a single choice for `baton run`, and always uses the Claude account that is signed in. A is kept for viewing only and cannot be chosen.
- When the main account changes, the history gets one line, without the email.
- A Claude session opened before the change may still send A's quota. Each session records its account when it opens, and numbers from a session that does not match are ignored. This is safe whether a running session stays on A or moves to B after `/login`; if it moves to B, fresh numbers come from the next scheduled check.

## Claude tokens and API keys

- Pressing "Add" or "Replace" makes the app save and then check right away, with no need to press "Check connection".
- If the check fails, the account is kept and the reason is shown, because the network may simply be down.
- Baton does not search the machine for existing tokens or API keys.
- Once added, a token keeps being updated on the schedule as it is today. An API key is never asked on the schedule.

## Interface

The "Accounts" screen keeps its Claude part and gets an "Other tools" section below it:

```text
Other tools
  Antigravity   a@example.com                     2 minutes ago
                Gemini       5 hours 100%   7 days 100%
                Claude/GPT   5 hours 100%   7 days 100%
  Antigravity   b@example.com   No longer signed in   26 hours ago
                Gemini       7 days 40%
```

- Only tools with an account are shown. A tool that is not installed, not signed in, uses an API key or cannot answer is hidden; if there are no tools, the whole section is hidden. A known account that temporarily cannot be asked still shows its old numbers.
- These rows have no "Use" button: the app only displays them and does not change the account of agy or Codex.
- Low-quota warnings share the existing threshold, and each window warns once until it resets.
- The menu bar still shows the quota of the Claude account in use; opening the menu also shows the other tools.

## Rules

- Stored apart from the list of Claude accounts, so that `baton run`, `baton use` and automatic switching can never pick another tool's account by mistake.
- Emails are stored only in the state folder on the machine, with `0600` permissions, and are not written to the history or to errors.
- The number and length of the windows follow what the tool returns and are not forced into 5 hours and 7 days.
- A broken or slow tool does not make the other tools lose their numbers.

## Not in this version

Changing accounts or opening sessions for agy or Codex; automatic switching between tools; a list of waiting sessions; API costs; tools other than the three above.

## Left to the implementer

File names, the JSON structure in `baton status`, how commands are found in PATH, whether to run one after another or in parallel, and the timeout of each command.