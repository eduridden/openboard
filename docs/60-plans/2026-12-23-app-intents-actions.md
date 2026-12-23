# OpenBoard actions in Spotlight and Shortcuts

2026-12-23 · Status: accepted 2026-12-23 (Julian: "Yes, build it", with the recommended choices; [decision](../50-decisions/2026-12-23-app-intents.md)) · Tier: **High**

Study: [App Intents](../10-research/2026-12-22-app-intents.md). Related: [iCloud sync study](../10-research/2026-12-23-icloud-sync.md), [decision: iCloud sync and iOS](../50-decisions/2026-12-23-icloud-sync-and-ios.md), [plan: prove iCloud signing](2026-12-23-icloud-signing-test.md).

## Goal

Julian can add an item, move an item, archive an item and list the items in progress from Spotlight and the Shortcuts app, without opening OpenBoard.

## Why

It saves clicks on the user's own board. It is a feature alongside the solid work, which the [north star](../00-project/north-star.md) allows (phase text, 2026-12-23). It must not weaken priorities 1 to 3: no data loss, the user can reverse every change, the history tells the truth about who did it.

## Non-goals

- No delete. The most an action does is archive.
- No Spotlight search of items or projects: no `AppEntity`, no `IndexedEntity`, no `OpenIntent`.
- No Siri phrases, no widget, no control, no Focus filter, no snippet card, no Siri AI tool intents.
- No iPhone or iPad actions. The logic goes in BoardKit, so a later iOS app can reuse it.
- No change to what the MCP tools do. They are not rewritten to use the new code. The only change to the server is in decision (a) and (b): refuse the name "Shortcuts", and one instruction line.
- No new size limit. The Mac app's rules stay as they are. Julian has not set limits (north star, "Still to be set by Julian").
- No push, no pull request, no install on the Mac without Julian's yes.

## Decisions needed (Julian)

### (a) What name the history shows for a change made by a shortcut

| Option | Effect |
|---|---|
| **1. "Shortcuts"** (recommended) | The change goes through `Library.acting(as: "Shortcuts")`. The history says "Shortcuts", not "the user". The archive guard applies. The Agent Changes window and item history show it. |
| 2. The user | The change is saved like the app saves, with no name. Simple, but a shell agent that runs a shortcut (see b) would look like Julian. |

Why 1: `BoardChange.actor` is documented as never the user, and `acting(as:)` is built for a named actor. "Shortcuts" names the route, which is true for Julian's own use and for any other caller. It passes `Library.usableName` today. A test will pin that. Today an MCP agent can call itself "Shortcuts", because agents name themselves.
Option 1 includes one more rule: an MCP agent cannot take the name "Shortcuts". Without it, an agent can give itself that name and its changes look like a shortcut. The server refuses the name when an agent introduces itself; the app's own actions still use it. A test pins both.

Blocks: the build of the write actions (wave 4). No north star change.

### (b) An agent with a shell can run a shortcut

`/usr/bin/shortcuts run "<name>"` runs a shortcut from a shell. It runs only a **saved** shortcut, so the route opens when you save one that uses an OpenBoard action. It is not proven whether a `shortcuts://` link on a web page can run one without asking you; the write hand script records this. So an agent with a shell could add, move or archive an item without the MCP server. The change would be recorded as "Shortcuts", not under the agent's own name. That pulls against north star measure 3 (the history names who did it) and the line that agents work only through the MCP server.

Facts: an agent with a shell can already edit `Library.json` by hand. That breaks never-lines 3 and 7, and nothing in the product stops it. The shortcut route is no wider than that, and it is better: archive only, written through `Store.edit`, recorded, reversible.

| Option | Effect |
|---|---|
| **1. Accept, record, document** (recommended) | Write actions record "Shortcuts". Say the limit in the cybersecurity docs. Agents are told not to use it (a line in the MCP server's instructions: "Do not run shortcuts to change the board; use these tools."). |
| 2. Ask first | Each write action calls `requestConfirmation()`: a dialog shows before it changes the board. Julian's own use in Spotlight gets a click each time. A shell agent is slowed, not stopped (it may have screen control). The route is still named "Shortcuts". |

Why 1: option 2 costs Julian every time and does not close the route. The north star says control means seeing and reversing, not asking first.
North star: option 1 needs no change if the "work only through the MCP server" line is read as a rule for agents. If Julian wants it to hold as a fact about the product, it can say so. Exact old text (Users, line 13):

> AI agents are in the picture but are never users: they are helpers the user oversees, and they work only through the MCP server, each under its own name.

Possible new text, **not edited, for Julian to approve or refuse**:

> AI agents are in the picture but are never users: they are helpers the user oversees, and they are meant to work only through the MCP server, each under its own name. A shortcut the user runs is recorded as "Shortcuts"; an agent that runs one from a shell is a known gap, recorded under that name and reversible.

Blocks: wave 4 only if Julian wants option 2.

### (c) Siri

Spotlight actions come with `AppShortcutsProvider` phrases, which Siri can use. It is not known whether Siri sends board text off the Mac.

What Apple's published pages say (read 2026-12-23):

- [Ask Siri, Dictation & Privacy](https://www.apple.com/legal/privacy/data/en/ask-siri-dictation/): without Siri AI, requests are processed on the device "whenever possible", and some still go to Apple. With Siri AI, a request may run on the device or on Private Cloud Compute, which Apple says is not stored or made accessible to Apple. When an app is allowed to work with Siri, the device may send context to Apple: names such as installed apps and shortcuts you added. The page does not name App Intents or the text an action returns.
- [Apple newsroom, June 2026](https://apple.com/newsroom/2026/06/apple-introduces-siri-ai-a-profoundly-more-capable-and-personal-assistant/): Siri's personal context reaches third-party apps that work with Spotlight. The mechanism is not described.

So it is **unproven** whether board text (item titles) leaves the Mac. Never-line 4 binds the apps, and the app would make no network call. Whether a system feature that sends text counts is Julian's call.

Option 1 below lowers this risk but does not remove it:

- Siri can run any **saved** shortcut by its name, with no phrases from the app.
- Values typed into a saved shortcut (titles, item references) sync through the Shortcuts app's own iCloud, not through OpenBoard's CloudKit database.
- The system may remember actions you run, with their values, for Siri suggestions (not proven).
- A shortcut can pass the list to web or AI actions, if you build it that way.

| Option | Effect |
|---|---|
| **1. No phrases, no `AppShortcutsProvider`** (recommended) | Actions in the Shortcuts app and, if proof AC-2 allows, Spotlight. No spoken phrases. The unknown stays open; hand script step records Siri's "Excluded Apps" setting. No north star change. |
| 2. Phrases, with Siri | The actions answer Siri by voice. Julian accepts that Apple's statements are not enough to rule out text leaving the Mac. Never-line 4 should then say so. |

If AC-2 shows Spotlight needs the provider, option 1 means Shortcuts only, and Julian chooses again.
North star: option 1, none. Option 2, exact old text (Never, line 4):

> **No network, except iCloud sync.** The apps may send the board only to the user's own private iCloud, through Apple's CloudKit. The board syncs within one iCloud account and is never shared with another. The MCP server never makes a network call. No other cloud storage or server, no telemetry, no analytics and no trackers. Any other feature that needs the network is refused until Julian changes this line (Julian, 2026-12-23).

Possible new text, **not edited**: the same, with this added before the last sentence: "The apps make no network call of their own for system features such as Spotlight, Shortcuts and Siri. What the system does with an action's answer is Apple's, and is outside this line."

## Approach

### What is proven and what is not

From the [study](../10-research/2026-12-22-app-intents.md) (build tests on a throwaway app):

- An app made by `swift build` has no intent data. Xcode's `appintentsmetadataprocessor`, run by hand on the `.swiftconstvalues` file with its output in `Contents/Resources`, makes `Metadata.appintents`.
- An ad hoc signature fails (no team ID). A free Apple Development signature works: Spotlight ran the action.
- macOS indexed the app in `~/Applications`, not in a temporary folder.
- **Not proven:** `dist/OpenBoard.app` (and `dist/` must not move: agents run the MCP server from inside it); the Shortcuts editor; whether Spotlight needs `AppShortcutsProvider`; that a system-started app can be sent to a sample board (see below); how long a certificate lasts.

Julian has a paid developer membership (the signing-test plan, 2026-12-23), so his Apple Development certificate may be the team's, not a free one. The proofs run with whichever he has. An answer for each is written in the research note (AC-1 to AC-4).

### Build: how it fits with the iCloud plans

Both this plan and iCloud sync change signing, `build.sh` and the conventions line "Xcode is not used". They share one change, made once, here, in `build.sh`:

1. A signing step with a hook for an entitlements file and an embedded provisioning profile. This plan fills neither. The sync plan fills both later, using what [prove iCloud signing](2026-12-23-icloud-signing-test.md) finds. No change to that plan's files.
2. The step finds the Apple Development identity at run time with `security find-identity`. It keeps the hash in a variable and never prints, logs or writes the name or team ID. The output is not echoed, and `set -x` is never on. If several are found it takes the first and says "several certificates, used the first" and nothing else.
3. Before signing it runs the intent data tool on the `.swiftconstvalues` files and puts the result in `Contents/Resources`. The tool and its flags are what the proof records. If the proof shows the Info.plist needs Xcode's build number, `build.sh` reads it at run time (`xcodebuild -version`) and writes it into the built plist only. No number in the repository.
4. **No Xcode, no tool, or no certificate:** the build still makes the app, as today (ad hoc, no actions), and ends with one line: "Built without actions: <which of the three is missing>." `./build.sh --no-actions` does the same on purpose. If the tool is there and fails, the build stops and the app in `dist/` stays as it was (the existing rule).
5. Tests run first, as today. The helper `openboard-mcp` is signed before the app.
6. The conventions line becomes: Xcode is used for the intent data step, and later for the iPhone app; without it the Mac app still builds. One edit to `conventions.md`, by the lead.

### A route for hand checks that can never touch the real board

The system starts the app for an action. That start has no shell, so `OPENBOARD_DATA` is not set, and the app would open the real board (never-line 7). Not allowed: a machine-wide variable (`launchctl setenv`).

Route: `./build.sh --sample` builds a **second app**, `dist/OpenBoard Sample.app`:

- Other bundle id and name ("OpenBoard Sample"), so macOS keeps it apart from the real app, its actions and its settings.
- Its built Info.plist has `LSEnvironment` with `OPENBOARD_DATA` set to a folder the script makes and fills with `Tests/BoardKitTests/Fixtures/sample-data.json` as `Library.json`. `Store.standard` already reads that variable. The folder is named at build time, so no home path is committed. `Resources/Info.plist` is not edited.
- The script refuses if that folder is the real data folder, and checks its own result with `plutil` before it ends: the key is there, the bundle id differs from the real one.
- No `openboard-mcp` helper in it: agents never connect to the sample.
- Julian puts it where macOS indexes apps (an install on the Mac, so it names Julian).

`LSEnvironment` for an app started by the system is **not proven** (AC-3). Julian checks the real `Library.json` "Modified" date in Finder before and after; no agent reads the real board. If the proof fails, the fallback is a sample-only build that reads its folder from a file in its own bundle. That is a code path in `Store.standard`: it needs a new, short decision before it is built.

The real app gets actions only after wave 3 passes on the sample.

### Code

- **BoardKit `BoardActions`** (new file): plain Swift, takes a `Store`. `itemsInProgress(project:)`, `addItem(project:title:lane:notes:)`, `moveItem(_:to:)`, `archiveItem(_:)`. Writes use `store.edit { $0.acting(as: BoardActions.name) { … } }`, the same shape as `Tools.write`. The name constant holds what Julian picks in (a). It returns small value types (reference, title, project, lane, claimed by), flattened to one line with `BoardChange.shown` and cut with the existing display cut. No new input limit.
- **Names move.** The name lookups (`project(named:)`, `item(named:)`, `lane(named:in:preferring:)`, `refuseIfArchived`, `quoted`, and the private `same` and `real`) move from `Sources/openboard-mcp/Names.swift` to `Sources/BoardKit/Names.swift` as `public`. The app target cannot import an executable target, so it could not call them. The MCP server keeps using them through `import BoardKit`. Text of every refusal stays word for word. Tests change only their `import` line.
- **App target** `Sources/OpenBoard/Intents/` (new folder): thin `AppIntent` types that call `BoardActions` with `Store.standard`. Parameters are text (project name, item reference like `WEB-12`, lane name), not entities. "List in progress" answers with a list of text lines, so no `AppEntity` is needed. Projects offer a pick list through `DynamicOptionsProvider`, text only; a lane is typed (as built). A refusal from `BoardActions` shows in the Shortcuts app as the same message the MCP tools give (including the real list of names).
- If the board file is missing, unreadable or newer, `Store` refuses and so does the action: nothing is written, the same message.
- No `AppShortcutsProvider` (decision c, option 1).
- An action runs inside the app, so a start by the system may open the main window. Checked by hand; not fixed in this plan unless it is a fault.
- The app polls the board file each second, so a change by an action shows within about a second. The app and the MCP servers write with the same lock.

Decision record needed (after Julian answers): `docs/50-decisions/2026-12-23-app-intents.md` (name, the shell gap, Siri, sample route, shared signing step).

## Data and security impact

- **Data:** the board only, on the Mac. Titles and notes, no secrets. No new file format. No network API: AppIntents is not one (measure 9 stays true).
- **Write path:** a second one besides the app and the MCP server. All go through `Store.edit`, so the lock and the backups apply. The actions only add, move and archive; `acting(as:)` also puts back anything a change would drop.
- **Roles and identity:** the history names "Shortcuts" (a). The known gap is (b).
- **Output goes where the user sends it.** A shortcut can pass the list to any other action, including web ones. That is Julian's choice and outside the app. The docs say so.
- **Board text is information, not instructions** (never-line 6): action answers hold names flattened and quoted, never run.
- **Signing and keys:** the certificate name and team ID are never printed, logged or committed. No key, token or password is used. A secret scan and a search for the team ID's form run on the final commit.
- **Not covered:** a locked or shared Mac. Whoever can run Spotlight on the Mac can run the actions. The same holds for the app.
- **Real board:** nothing here touches it before Julian runs the real-app hand check (wave 4, last step).

## Safety rules added by the threat model

The security check of 2026-12-23 rated two risks High: the sample app can fall back to the real board, and the sample build can write to the real folder. These rules are required. Where one differs from the text above or below, the rule wins.

| Rule | What the build must do | Checked by |
|---|---|---|
| S1 Sample app fails closed | Before it reads anything, an app with the sample bundle id quits with a message if its data folder is unset or is the real one (or a parent or child of it). An action in that app checks the same before it reads the store (`IntentStore.swift`). The test is a pure function in BoardKit. Without it, a missed `LSEnvironment` makes the sample open the real board, and the app's start-up image clean-up runs on it. | `swift test`; AC-3 also needs proof that the sample content was shown, and that the real `Images` folder did not change |
| S2 Safe seeding | `--sample` compares resolved paths (not text) before any write. It never deletes the sample folder, and overwrites `Library.json` only in a folder that holds its own marker file. The folder is `dist/sample-data/` (ignored by Git, not in `/tmp`, not inside an app). `dist/OpenBoard.app` does not change, and the real app never gets `LSEnvironment`. | AC-8 |
| S3 No early actions in the real app | Until the write hand checks (AC-20) pass, a plain `./build.sh` makes the app **without** actions. Actions need `./build.sh --actions`, used for proofs only. After AC-20, **and only with your yes**, actions become the default (task T11), with `--no-actions` to leave them out. | AC-5, AC-6 |
| S9 Test the right app | Each hand script makes you read the app name on the action before you run it. It must say "OpenBoard Sample". | AC-19, AC-20 |
| S10 Empty folder | A missing board file in a folder that had a board is refused. In a truly empty folder, an action makes a new board, as the app does. | AC-16 |
| S4 Signing | Use only an identity that starts `Apple Development:`. Never Developer ID or Distribution. Hold back `codesign`'s own error text and print a fixed message. Check the output of a failed run too. | AC-5 |
| S5 Source guard | The guard also covers `BoardActions.swift`: every write goes through `acting(as:)`, and there is no delete. No logging calls and no donation calls in either place. | AC-17 |
| S6 Hostile text | Tests put newlines, hidden direction marks and very long text into title, project, lane and claim name, and each comes out as one safe line. A claimed item is in the parity test. | AC-10, AC-14 |
| S7 Pick by key | A project pick list passes the project key, not the name, so two projects with one name cannot be mixed up. | `swift test` |
| S8 Say what is left | The cybersecurity docs get rows for: the name "Shortcuts", saved shortcuts that any caller can run, no limit on how many changes a script makes (the daily backup is the way back), text that leaves through system features, and the change from ad hoc to a Development signature. | AC-24 |

If you choose "Always Allow" when macOS asks for the signing key, then every later `codesign` run, agents' builds included, can use the key with no prompt.

## Acceptance criteria

`swift test` unless marked (hand) = Julian by hand, on the sample app, never the real board.

**Proofs (wave 1), recorded in `docs/10-research/2026-12-23-app-intents-proofs.md`**

- **AC-1 (hand)** A throwaway app outside the repo, with one read-only action and no `AppShortcutsProvider`: the note says yes or no for Spotlight listing and running it, and yes or no for the Shortcuts editor listing and running it.
- **AC-2 (hand)** The same app at the path `dist/OpenBoard.app` would have: is it indexed? If not, does a symlink in `~/Applications` work, and does a copy? The note names the first that works. If only a copy works, that is Julian's decision (open question 1).
- **AC-3 (hand)** A sample-style throwaway whose plist has `LSEnvironment`: started by Spotlight and by Shortcuts, it opens the sample folder. The real `Library.json` "Modified" date is the same before and after (Julian).
- **AC-4** The note holds: the exact tool command and flags with placeholder paths, where the `.swiftconstvalues` files are, whether the plist needs Xcode's build keys, the end date of the signing certificate (no name, no team ID), and whether a rebuilt app with a changed action refreshes the system's list. It holds no certificate name, team ID, or home path.

**Build (wave 2)**

- **AC-5 (hand)** With Xcode and a certificate, `./build.sh --actions` (rule S3) makes `dist/OpenBoard.app` with `Contents/Resources/Metadata.appintents`, with helper and app signed by the Development identity; `codesign --verify --deep --strict` passes. A grep of the build output for "Apple Development" and for a ten-character team ID finds nothing.
- **AC-6 (hand)** `./build.sh --no-actions` makes an app like today's (ad hoc, no `Metadata.appintents`) and prints the one-line reason. Without the certificate or the tool, the plain build does the same.
- **AC-7** The tests still run first and stop the build when one fails. A failed intent data step stops the build and leaves the app in `dist/` as it was.
- **AC-8 (hand)** `./build.sh --sample` makes `dist/OpenBoard Sample.app` with another bundle id, `LSEnvironment` pointing to a seeded sample folder, and no helper. It refuses if the folder is the real one. `Resources/Info.plist` is unchanged (`git diff` empty).

**Code (waves 1, 2, 4)**

- **AC-9** The lookups and `quoted` are in BoardKit. `Sources/openboard-mcp` holds no copy. Every existing test passes with only `import` lines changed; no assertion or text changed.
- **AC-10** `BoardActions.itemsInProgress` on the sample board returns exactly the not-archived items in a Doing-status lane, in board order, for one project or all active projects, each with the name of any agent that claimed it. An archived project's items are left out. An unknown project is refused with the real project names. Names are flattened to one line.
- **AC-11** `addItem` adds an item to the named project, to the named lane or the first lane, and returns its reference. The history entry "created" has the actor from (a), never empty and never the user. A blank title is refused by the library as it is today.
- **AC-12** `moveItem` finds the lane by name or status as the MCP tool does, moves the item to the top, and the history shows the status change under that actor. An archived item and an unknown lane are refused with the MCP text.
- **AC-13** `archiveItem` archives and records "archived" under that actor. Archiving an archived item says so and changes nothing. `restore_item` brings it back. No function in `BoardActions` deletes: after each action, the count of items and projects is not lower.
- **AC-14** For each write, the same input through the MCP tool and through `BoardActions` gives equal boards, apart from ids, times and the actor.
- **AC-15** A `BoardActions` add and an MCP `create_items` run at once on one folder: both items are there.
- **AC-16** With a missing, unreadable, damaged or newer board file, each action fails with the `Store` message and writes nothing. (The existing load-failure tests are the model.)
- **AC-17** A source guard test fails if a file in `Sources/OpenBoard/Intents/` calls `.edit(`, builds a `Library`, uses `FileManager`, `URLSession` or `Network`, or reads `Store.standard` outside one file (`IntentStore.swift`); and if an intent's `perform` does not call `BoardActions`. No `AppShortcutsProvider`, `AppEntity` or `IndexedEntity` appears (decisions c and non-goals).
- **AC-18** `Package.swift` still has no outside dependency, and no file outside the sync code uses a network API (the measure 9 command).

**App, by hand on the sample app (waves 3 and 4)**

- **AC-19 (hand)** Not open: Spotlight and Shortcuts list the actions and run "List items in progress"; the answer matches the sample board.
- **AC-20 (hand)** Open: add, move and archive change the board in the window within about two seconds. The item's history shows the name from (a). Agent Changes shows project-level changes as before. A change made by hand in the app and one made by a shortcut at once lose nothing.
- **AC-21 (hand)** Nothing in the actions can delete: the list has no delete action, and the archive is undone from the app's Archive.
- **AC-22 (hand)** The real board: Julian's own check after wave 4, with the real app, one list and one add on a project he names, and then he archives it.

**All**

- **AC-23** `swift test`, `./build.sh`, `node scripts/check-doc-links.mjs` and `node scripts/check-secrets.mjs` pass. No certificate name, team ID or home path is in the tracked files.
- **AC-24** The docs change in the same commits: conventions (Xcode line and the two new build flags), cybersecurity docs (write path, "Shortcuts" name, the shell gap, Siri), a component doc, the hand scripts, the indexes.

## Test plan

- **Unit:** BoardKitTests for each `BoardActions` function on the sample board; AgentTests for parity (AC-14, AC-15) and for the moved lookups. A guard test for the intent sources. A test that "Shortcuts" is a usable name.
- **Integration:** two writers at once (AC-15); failure files (AC-16).
- **Playwright:** none. There is no web UI.
- **Hand scripts** (`docs/75-usertests/`): `2026-12-23-app-intents-read.md` (wave 3: sample build, Spotlight, Shortcuts, list) and `2026-12-23-app-intents-write.md` (wave 4: add, move, archive, the name in history, the real-board check). Each script says first: use the Sample app only, and checks the real board's "Modified" date. Both indexed in that folder's README.
- **Docs to update:** `conventions.md`, `cybersecurity.md`, `cybersecurity-controls.md`, `docs/30-components/app-intents.md`, `docs/50-decisions/README.md` and the new record, `docs/README.md`, this plan's status.

## Files

New: `Sources/BoardKit/BoardActions.swift`, `Sources/BoardKit/Names.swift`, `Sources/OpenBoard/Intents/*.swift`, tests, the research note, two hand scripts, a decision record, a component doc.
Changed: `build.sh`, `Sources/openboard-mcp/Names.swift` (removed), `Sources/openboard-mcp/Server.swift` or `Tools.swift` (one instruction line, only if (b) option 1), docs.
Not changed: `Package.swift` (the AppIntents framework is part of the system and needs no entry; verified in wave 3), `Resources/Info.plist`, `Store.swift`, `Library.swift`, `dist/`'s place.

## Waves

No two tasks in a wave share a file. Each builder has its own worktree. The lead merges each branch alone and runs `swift test`, then writes the shared files.

| Wave | Task | Agent | Files | Goal |
|---|---|---|---|---|
| 1 | T1 | node-firebase-builder | throwaway app outside the repo; `docs/10-research/2026-12-23-app-intents-proofs.md` | Build the throwaway apps and the steps Julian runs for AC-1 to AC-4; write the note from his results. Installs on the Mac are Julian's. |
| 1 | T2 | node-firebase-builder | `Sources/BoardKit/Names.swift` (new), `Sources/openboard-mcp/Names.swift` (remove), `Tests/AgentTests/QuotedNamesTests.swift` and any other test that names the moved helpers (import lines only) | Move the lookups (AC-9). |
| 2 | T3 | node-firebase-builder | `build.sh` | Signing step, intent data step, `--actions`, `--no-actions`, `--sample` (AC-5 to AC-8, rules S2 to S4). Uses T1's recipe. |
| 2 | T10 | node-firebase-builder | `Sources/BoardKit/SampleGuard.swift` (new), `Tests/BoardKitTests/SampleGuardTests.swift` (new), `Sources/OpenBoard/OpenBoardApp.swift`, `Sources/OpenBoard/AppModel.swift` | The sample app fails closed (rule S1). |
| 2 | T4 | node-firebase-builder | `Sources/BoardKit/BoardActions.swift` (new), `Tests/BoardKitTests/BoardActionsReadTests.swift` (new) | `itemsInProgress` and the name rule (AC-10, partly AC-16). |
| 3 | T5 | node-firebase-builder | `Sources/OpenBoard/Intents/IntentStore.swift`, `ListInProgressIntent.swift` (new) | The read-only action (AC-19). |
| 3 | T6 | test-engineer | `Tests/BoardKitTests/IntentSourceGuardTests.swift` (new) | The source guard and the no-network command (AC-17, AC-18). |
| 3 | T7 | docs-engineer | `docs/75-usertests/2026-12-23-app-intents-read.md` (new) | Hand script for waves 2 and 3. |
| 4 | T8 | node-firebase-builder | `Sources/BoardKit/BoardActions.swift`, `Tests/BoardKitTests/BoardActionsWriteTests.swift` (new), `Tests/AgentTests/BoardActionsParityTests.swift` (new), `Sources/OpenBoard/Intents/AddItemIntent.swift`, `MoveItemIntent.swift`, `ArchiveItemIntent.swift` (new) | Write functions and the three intents, one task so the intents never run ahead of the tests (AC-11 to AC-16). |
| 4 | T9 | docs-engineer | `docs/75-usertests/2026-12-23-app-intents-write.md`, `docs/30-components/app-intents.md` (new) | Write hand script and the component doc (AC-20 to AC-22, AC-24). |

| 5 | T11 | node-firebase-builder | `build.sh` | After AC-20 and Julian's yes: actions are the default (rule S3). AC-22 comes after this. |
| 4 | T12 | node-firebase-builder | `Sources/openboard-mcp/Tools.swift`, `Tests/AgentTests/ShortcutsNameTests.swift` (new) | Only if Julian takes option 1 in (a) and (b): refuse the name "Shortcuts" for an agent, and add the instruction line. |

**Gates:** wave 2 starts when Julian has run the proofs and seen the note. Wave 4 starts when Julian has run the read-only hand script on the sample app. No write code is in the repository before that.

**Lead writes at the end of each wave:** `docs/75-usertests/README.md`, `docs/60-plans/README.md` and `docs/README.md` (status, indexes), `docs/00-project/conventions.md` (wave 2), `docs/cybersecurity.md` and `docs/cybersecurity-controls.md` (wave 4), `docs/50-decisions/` record and README (wave 1, after Julian's answers), OpenBoard items. The lead also runs, after wave 4: the verify hook, the independent reviewer, the security assessor (`npm audit` has no subject: no Node lockfile; the reviewer checks `Package.swift` instead), the test engineer, the docs engineer, `code-simplifier`, then `swift test`, `./build.sh` and the secret scan on the final commit.

## Before T11

Third-party tools say they can run an installed app's actions directly, with no saved shortcut (seen in a web search on 2026-12-24, **not checked**). If so, the shell gap in decision (b) is wider than what was accepted. Check it by hand and ask Julian again before actions become the default.

## Tasks

T1 to T10 and T12 are built on the branch `feat/app-intents` (2026-12-24); the status column below is the plan as written.

| id | task | wave | files | deps | status | commit |
|---|---|---|---|---|---|---|
| T1 | Proof apps and research note | 1 | see Waves | Julian's hand runs | to do | |
| T2 | Move the name lookups to BoardKit | 1 | see Waves | none | to do | |
| T3 | `build.sh`: signing, intent data, `--no-actions`, `--sample` | 2 | `build.sh` | T1 | to do | |
| T10 | Sample app fails closed | 2 | see Waves | none | to do | |
| T4 | `BoardActions`: list in progress | 2 | see Waves | T2 | to do | |
| T5 | The read-only intent | 3 | see Waves | T3, T4 | to do | |
| T6 | Source guard tests | 3 | see Waves | T5 started | to do | |
| T7 | Read hand script | 3 | see Waves | T3 | to do | |
| T8 | Write functions, parity tests, three intents | 4 | see Waves | T5, Julian's gate, (a), (b) | to do | |
| T9 | Write hand script and component doc | 4 | see Waves | T8 | to do | |
| T12 | Refuse the name "Shortcuts" for agents | 4 | see Waves | (a), (b) | to do | |
| T11 | Actions on by default | 5 | `build.sh` | AC-20, Julian's yes | to do | |

## Open questions for Julian (each has a default)

1. If `dist/OpenBoard.app` is not indexed (AC-2): a symlink in `~/Applications` (default if it works), or a copy that `build.sh` makes there? A copy means two apps on the Mac. Decided after the proof.
2. Which Apple identity signs: your paid team's Apple Development certificate (default, you have it) or a free one? The build only needs one.
3. Actions answer in plain text lines, not as items the system knows (default). That keeps Spotlight search of items out of this plan.
4. Names of the actions: "Add Item", "Move Item", "Archive Item", "List Items in Progress" (default).
5. "List in progress" shows all active projects unless one is named, and shows who claimed each item (default).
6. Add item with no lane goes to the project's first lane, as `create_items` does (default).
7. The sample app is installed in `~/Applications` by you, once per rebuild (default). OK?

PROPOSAL (julian): after this, let the MCP tools call `BoardActions` for add, move and archive, so the rules live in one place. Not in this plan: it changes the agents' path.
PROPOSAL (julian): Spotlight search of items (`IndexedEntity` with an open action) as a later plan, after Siri's behaviour with board text is known.
