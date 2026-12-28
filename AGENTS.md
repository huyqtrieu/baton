# Working on Baton

A Blood package (`package.blood`, sources in `src/`) and a SwiftUI app (`app/`) that runs the resulting `baton` binary.

- Read `docs/architecture.md` first. Its rules on secrets, spending and switching are not negotiable.
- Blood: `blood guide` for syntax, `blood guide std` for signatures. Pinned to 0.0.25.
- Inner loop: `blood test`. Before a commit: `make check && make test`.
- Everything that depends on Claude Code belongs in `src/contract.blood`.
- A change to `baton status --json` or to a command the app runs also changes `docs/app-contract.md`.
- Text shown to people is Vietnamese. Code, comments and commits are English.
- Tests never use a real token, the real Keychain or the real home directory.
