# OpenBoard actions (Spotlight and Shortcuts)

*Status: in build, wave 4 of the [plan](../60-plans/2026-12-23-app-intents-actions.md) (OBD-42, OBD-43) · Owner: Julian*

## What it does

Four actions let Julian use his board from Spotlight and the Shortcuts app without opening OpenBoard: **Add Item** (Project, Title, Lane, Notes), **Move Item** (Item, Lane), **Archive Item** (Item) and **List Items in Progress** (Project). The actions add, move and archive. None can delete. A change made by an action is recorded in the history as **Shortcuts**.

## How it works

1. The system starts the app, or asks the running one, to run an action.
2. The action in `Sources/OpenBoard/Intents/` is thin. It opens the store through `IntentStore.swift` and calls `BoardActions` in `Sources/BoardKit/BoardActions.swift`.
3. `IntentStore` first runs the sample guard ([`SampleGuard`](../../Sources/BoardKit/SampleGuard.swift)): the sample app quits its action with a message if its data folder is unset or is the real one.
4. A write runs as `store.edit { $0.acting(as: BoardActions.name) { … } }`, the same shape the MCP tools use. `Store.edit` holds the lock and reads the newest file first. `acting(as:)` puts back, as archived, anything a change would lose, and records the change under "Shortcuts".
5. The answer is plain text lines. Board names are flattened to one line, cut and quoted, so board text cannot pass for the answer's own words.
6. The app polls the board file each second, so a change shows in the open window within about two seconds.

The name lookups (`project(named:)`, `item(named:)`, `lane(named:in:preferring:)`, `refuseIfArchived`, `quoted`) are shared with the MCP server and live in `Sources/BoardKit/Names.swift`. A refusal reads the same from an action as from an MCP tool, and it shows in the Shortcuts app in its own words, not as a general failure (the `BoardError` text extension in `IntentStore.swift`).

Rules the code keeps:

- No delete anywhere in `BoardActions`. Archive only. An archived item is brought back from the app's Archive.
- No `AppShortcutsProvider`, so no Siri phrases (plan, decision c, option 1). No `AppEntity` or `IndexedEntity`, so no Spotlight search of items.
- No network call. AppIntents is a system framework, not a network API.
- No logging of board text.
- A source guard test fails if an intent edits, builds a library, reads `Store.standard` outside `IntentStore.swift`, or does not call `BoardActions`.

## Data it reads and writes

The board's `Library.json` only, in the folder `Store.standard` names (`OPENBOARD_DATA` if set). Writes go through `Store.edit`, so the lock and the daily backup apply. No new file and no new format. A missing, unreadable, damaged or newer file is refused with the `Store` message and nothing is written.

History: an item change records the actor "Shortcuts". The name is refused for an MCP agent (task T12), so an agent cannot pass its changes off as a shortcut. Item history shows each change; Agent Changes shows only project, lane, label and module changes, as before.

## The sample app

Hand checks run on a second app, `dist/OpenBoard Sample.app`, built by `./build.sh --sample`. It has its own bundle id and an `LSEnvironment` that points `OPENBOARD_DATA` at `dist/sample-data/`, seeded from `Tests/BoardKitTests/Fixtures/sample-data.json`. It holds no MCP helper. Since 2026-12-24 a normal build puts the actions in the real app (task T11, Julian). Hand scripts: [read](../75-usertests/2026-12-23-app-intents-read.md), [write](../75-usertests/2026-12-23-app-intents-write.md).

## Gotchas

- An app from `swift build` has no intent data. `build.sh` runs Xcode's intent data tool and needs an Apple Development signature. Without Xcode, the tool or a certificate, the app builds without actions and says so.
- Open the app once after each build, or Spotlight and Shortcuts do not list its actions.
- Read the app name under an action. "OpenBoard Sample" is the safe one for hand checks (rule S9).
- In the current Shortcuts app, `⌘N` does nothing. Run `open "shortcuts://create-shortcut"`.
- An action runs inside the app, so a start by the system may open the main window. Checked by hand.
- `dist/` must not move: agent apps run the MCP server from inside it.

## Known gaps and what they mean

These are also in [cybersecurity](../cybersecurity.md) rows (rule S8). Plain words:

- **An agent with a shell can run a saved shortcut** (`shortcuts run`), and the change is recorded as "Shortcuts", not under the agent's name. The MCP server tells agents not to. The plan's decision (b) accepts and records it. The write hand script records whether a `shortcuts://` link can run a saved shortcut with no question.
- **Anyone who can use Spotlight or Shortcuts on the Mac can run the actions.** The same holds for the app.
- **A saved shortcut can be run by any caller**, and there is no limit on how many changes one script makes. The daily backup is the way back.
- **Output goes where the user sends it.** A shortcut can pass the list to a web or AI action. That is outside OpenBoard.
- **Siri is unproven.** It is not known whether board text leaves the Mac through system features. No phrases are offered. The Siri excluded-apps setting is recorded by the write hand script (decision c).
- **Signing changes** from ad hoc to an Apple Development signature when actions are built. The certificate name and team ID are never printed or committed.

## Follow-ups

- Not checked: whether third-party tools can run the actions with no saved shortcut. If they can, a change they make is recorded as "Shortcuts".
- PROPOSAL (julian): let the MCP tools call `BoardActions` for add, move and archive, so the rules live in one place.
- PROPOSAL (julian): Spotlight search of items (`IndexedEntity`), after Siri's behaviour with board text is known.
