# OpenBoard adopts the standard docs method

2026-12-22 · Status: accepted — Julian asked for the docs to be set up; the adaptations below are proposed by the agent that did the setup and wait for Julian's review.

## Context

OpenBoard had one document, the repository README. The owner's working rules ask every project to document itself the same way, in numbered `docs/` folders, with a north star that only the owner changes. A hook blocks code edits until `docs/00-project/documentation.md` and `docs/00-project/north-star.md` exist.

The standard template was written for web applications that run in a cloud project. OpenBoard is a native macOS app with a local MCP server, and its repository is public.

## Decision

OpenBoard uses the standard docs method. The template was copied in whole, and these parts were changed to fit:

- **No cloud wording.** Lines about a cloud project, emulators, test logins and deploys now describe a local app run on sample data.
- **Public repository.** [documentation.md](../00-project/documentation.md) rule 7 and [conventions.md](../00-project/conventions.md) say that docs never hold personal details, home-folder paths, real board data or the names of the owner's other projects.
- **No `initial-scope.md`.** OpenBoard existed before the docs, so it has no written first request.
- **The README stays where it is.** The repository README is the public front page and keeps its agreed wording. The docs link to it and do not copy it.
- **Docs scripts.** `scripts/check-doc-links.mjs`, `scripts/check-secrets.mjs` and `scripts/install-hooks.mjs` came with the template. They need Node.js. The app does not.
- **No `package.json`.** The template adds two npm scripts to it. OpenBoard has none, so the Git hook is installed by running `node scripts/install-hooks.mjs` once in each clone.
- **Cybersecurity docs.** [cybersecurity.md](../cybersecurity.md) is filled with what the code shows. [cybersecurity-controls.md](../cybersecurity-controls.md) stays an empty skeleton: Julian said on 2026-12-22 that a personal tool needs no outside review.

## Consequences

- Code edits stayed blocked until the north star was written, later the same day.
- Every later change ships its docs in the same commit.
- A person who clones the repository needs Node.js only to run the docs checks.
