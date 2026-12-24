# Actions in Spotlight and Shortcuts

2026-12-23 · Status: accepted — Julian approved the plan with its recommended choices

## Context

Julian wants to add, move, archive and list items from Spotlight and the Shortcuts app. The [plan](../60-plans/2026-12-23-app-intents-actions.md) put three choices to him.

## Decision

- A change made by a shortcut is recorded as "Shortcuts". An MCP agent cannot take that name.
- An agent with a shell can run a saved shortcut. This is accepted, written down, and agents are told not to do it. No action asks before it changes the board.
- No Siri phrases and no `AppShortcutsProvider`. Siri can still run a shortcut the user saves.
- The plan's defaults and its safety rules (S1 to S10) stand.

No north star change.

## Consequences

- A shortcut becomes a third way to write the board, beside the app and the MCP server. All three save through `Store.edit`.
- Whether board text leaves the Mac through system features stays unproven.
- Nothing limits how many changes a script makes. The daily backup is the way back.
- The build needs Xcode's intent data tool and an Apple Development signature. Without them the app still builds, with no actions. So does a source tree with no action in it, because the tool then writes nothing.
