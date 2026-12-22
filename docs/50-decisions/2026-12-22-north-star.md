# The north star and the choices made for it

2026-12-22 · Status: accepted — every choice below is Julian's, made in the north star interview. Julian confirmed the wording of [north-star.md](../00-project/north-star.md) the same day.

## Context

OpenBoard had no north star. A hook blocks code edits until one exists. Before the interview, a [read-only scan](../10-research/2026-12-22-codebase-scan.md) of the whole codebase listed the gaps the north star must guard against.

## Decision

Julian chose, on 2026-12-22:

- **Name and reach.** The product is OpenBoard. It is built for one person only.
- **Position.** The board is the source of truth for the state of work.
- **Agents.** Agents are helpers the user oversees, never users. OpenBoard must work with Claude Code, the Claude desktop app and Antigravity.
- **Clashes.** When the user's edit and an agent's edit clash, the last save wins.
- **Ranking.** Data never lost, then control of the agents, then a truthful record, then smooth agents, then a native look.
- **Control without stops.** Agents do not stop to ask. Every agent change must be in the history and reversible instead.
- **The user's delete is final.** Scan gap H1 is accepted, not fixed: a thing the user deletes in the app does not come back.
- **`attach_image` stays open.** An agent may attach any image file the Mac user can read. Scan gap M6 is accepted.
- **Agents may remove links and images, after this phase.** This changes the earlier rule that only the user removes them. Each removal must be in the history and reversible.
- **No network, ever,** unless Julian changes the never-line.
- **This phase adds no feature.** It closes the scan's gaps and adds the missing tests.
- **The build runs the tests first.**
- **No accessibility measure.**
- **The original's export format may be dropped.**
- **Sign-off is Julian's alone.** No outside review. The cybersecurity docs stay short.

## Departures from the standard method

- **Global never-lines.** The north star method says to always include the standard never-lines about a secret store, a cloud AI service, tenants and deploys. Julian said they have no subject here: OpenBoard is a local app with no cloud AI and no secrets to manage. The north star carries their intent in local form, in never-lines 4, 5, 7 and 10.
- **No production URLs.** There are none to list or block.

## Consequences

- The code-edit block lifts once the north star file is on disk.
- Three answers pull against earlier rules. They are written as their plain reading, and Julian confirmed them: the promise now says agents never delete "an item or a project"; "older versions of macOS, maybe later" sits beside the design rule of current macOS only; and "more than one user, maybe later" sits beside "built for one person".
- The scan's H1 and M6 are closed as accepted risks. M14, deleting without asking in the Archived Items sheet, stays open.
- The project has no `verify:` line for the standard verify hook yet. `swift test` is the check; the line is to be set.
