# Working on Baton

A Blood package (`core/`) and a SwiftUI app (`app/`) that runs the resulting `baton` binary.
Folders group files by feature; `docs/architecture.md` says what goes where.

- Read `docs/architecture.md` first. Its rules on secrets, spending and switching are not negotiable.
- Blood: `blood guide` for syntax, `blood guide std` for signatures. Pinned to 0.0.25.
- Inner loop: `blood test` in `core/`. Before a commit: `make check && make test`.
- Everything that depends on Claude Code belongs in `core/src/claude/contract.blood`.
- A change to `baton status --json` or to a command the app runs also changes `docs/app-contract.md`.
- Everything is in English: text people see, documents, code, comments and commits.
- Tests never use a real token, the real Keychain or the real home directory.
