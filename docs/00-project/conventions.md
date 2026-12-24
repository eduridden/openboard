# Working conventions

Short working rules. The documentation method is [documentation.md](documentation.md). The owner's general working rules are kept outside this repository; where they differ from this file, this file wins for OpenBoard.

## Documentation

A change ships its docs in the same commit. `node scripts/check-doc-links.mjs` reports 0 broken links before you finish.

## This repository is public

Before every commit, check the change for keys, secrets, personal details, home-folder paths and real board data.

- Commits use the name and the noreply address set in this repository's own Git config.
- The agent skills that go with OpenBoard are kept outside this repository.
- Tests and live checks use sample data only: set `OPENBOARD_DATA` to a temporary folder and copy `Tests/BoardKitTests/Fixtures/sample-data.json` into it as `Library.json`. Never use the real board.

## Secrets

OpenBoard uses no keys, tokens or passwords, and none may live in a file inside this project. `node scripts/check-secrets.mjs` scans a commit for secrets. It runs by itself only after `node scripts/install-hooks.mjs` has installed the Git hook, once in each clone. The scan is a backstop: it can miss a secret, so the check by eye before each commit still applies.

## Code

- **Language:** Swift 6.4, Swift 6 language mode. SwiftUI for the app.
- **Package manager:** Swift Package Manager (`Package.swift`). There are no outside dependencies.
- **Platform:** macOS 27 only. The app builds with the Command Line Tools, so write no code that needs Xcode: `@State`, `#Preview` and `@Entry` are not available; use `@ViewState` from `Sources/OpenBoard/Support.swift`. Xcode is used for one build step, the data for Spotlight and Shortcuts actions, and later for the iPhone app. Without it the Mac app still builds, with no actions.
- **Node.js** is needed only for the three scripts in `scripts/`. The app does not use it.

| Command | What it does |
|---|---|
| `swift test` | Runs the tests: `BoardKitTests` for the data and `AgentTests` for the MCP server |
| `./build.sh` | Runs the tests first and makes no app if one fails. Then builds `dist/OpenBoard.app` with an ad hoc signature (no developer identity, not notarised). If a later step fails, the app already there is left as it was |
| `./build.sh --open` | Builds it, then opens it |
| `./build.sh --no-actions` | Builds it without Spotlight and Shortcuts actions (ad hoc signature). A normal build has them: that needs Xcode and the Mac's Apple Development certificate, and without either it builds without actions and says why |
| `./build.sh --sample` | Builds `dist/OpenBoard Sample.app`, a second app with actions that uses only sample data in `dist/sample-data`. For hand checks |

- `swift build`, `swift test` and `./build.sh` start a sandbox of their own, so they fail inside another command sandbox. Run them outside it.
- `dist/` is ignored by Git, but it must stay where it is: connected agents run the MCP server from inside `dist/OpenBoard.app`.
- After a rebuild, the app and each agent's app must be reopened before they run the new version.

## Agents and the board

Through the MCP server, an item or a project can only be archived, never deleted. A delete request is not refused: it becomes an archive, and the answer says so. Every agent's change goes through `Library.acting(as:)`. Agents cannot remove a link or an image.

## Branches

One branch per unit of work off `main` (`feat/`, `fix/`, `chore/`, `docs/`, `refactor/`). Remote: GitHub. New commits go on top of the old ones on `main`: never force-push and never rewrite history. Julian approves every push and merge.

## README and licence

`LICENSE` stays word for word as the original MIT text. The README keeps the original author's credits. Ask Julian before changing either.
