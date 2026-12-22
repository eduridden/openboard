# Make it solid, wave 2: scope brief

2026-12-22 · Status: proposed (scope brief for wave 2 of the [accepted plan](2026-12-22-make-it-solid.md)). The wave 2 threat model is still to be written and folded in

## Needs Julian

Each has a default the build takes, so nothing waits. Answer 1 and 2 before the build if you can: they change what is stored.

1. **You cannot see the new records in the app.** Lane, label and module changes are stored in the library file and shown nowhere: not in the inspector, not in an agent's answers. Putting one back is a tested method with no button, because this phase adds no screen. The [north star](../00-project/north-star.md) says the user can see and reverse every agent change, so for these three this is only partly met. **Default:** store, do not show. A screen for it would be a new feature that you would have to ask for.
2. **An agent creating, archiving or restoring a project leaves no record.** Never-line 2 says every agent change has one. OBD-2 names lanes, labels and modules only. **Default:** not in this wave; it becomes a new board item. If you say yes later, it needs another file format number, or an older wave 2 server would drop the new part when it saves. Saying yes now adds it to builder A's work at little cost.
3. **Your own lane, label and module changes.** The north star's opening says every change is on record. Today yours are not, and OBD-2 is about agents. This has a cost: putting a lanes record back is refused when the lanes are no longer as the agent left them, and your own edits leave no record. So after you rename or reorder a lane in the app, the earlier agent lanes records of that project are refused until you restore the lanes by hand. **Default:** agents' changes only.
4. **One README line.** It says the library file is format 15. **Default:** the build does not touch `README.md`; the lead shows you the old and new line, with 16, and edits it only on your yes.

## Goal

Build OBD-2 (agents' lane, label and module changes are recorded and can be put back), OBD-10 (an export says which images it left out) and the writing half of OBD-15 (two hand-check scripts).

## Why

These close scan gaps M2 and M13 and serve north star measures 2, 6 and 11. Non-goals: no new screen, tool or tool argument; no history for projects or for the user's own board changes (defaults above); no size cap on history (OBD-8); no notice on import (OBD-23); no import warning (OBD-5); running the hand checks (wave 5).

## Risk tier

**High.** The wave changes the file format, the history, the path every agent write goes through, and export. Checks: threat model, builders, test engineer, security assessor, docs engineer, independent reviewer, then the full check on the final commit.

**Data and security impact.** All data stays on the Mac. There are no roles, tenants, sign-in or AI calls. The library file gains a list of records that hold lane, label and module names, item ids and agent names. Exports carry that list for the exported projects.

## Decision: format 16

OBD-2 needs a new file format number. Read from the code:

- A history entry must name an item. `Change.init(from:)` requires `task_id`, so an entry without one fails to decode, and the file reads as damaged, which advises putting back a backup.
- `Library.data()` keeps only entries whose item exists, so a save drops any other.
- `BoardFile` writes only the keys it knows, so a format 15 copy would also silently drop a new list.

So `BoardFile.current` becomes 16 and the records go in a new list, `board_history`, with a new type. `history` and `Change` do not change. Builder A writes the decision record.

**What older copies do with a format 16 file.** The version guard runs before anything else is decoded. A wave 1 app says to open the newer app. A server from an older build answers every tool call, reads included, with "This file is from a newer OpenBoard (format 16)." and changes nothing. A build from before wave 1 also refuses, but its screen advises putting back a backup: do not follow it.

**Install.** Quit the app and all three agent apps, run `./build.sh`, reopen them. The first save copies the file to `Backups/Before format 16.json`. Going back to an older build means putting that copy back and losing the work done since.

**Exports stay format 14** and carry `board_history` as an extra key, which older builds and the original app ignore. So a full export leaves no record out.

## Rules for every builder

- The [wave 1 brief's rules](2026-12-22-solid-wave-1-brief.md#rules-for-every-builder) hold: no network, no dependency, sample data only, one save path, own worktree and branch, failing test first, no weakened test, nothing pushed.
- Edit only your own files. A need outside them goes in your hand-back.
- Tests may be changed only where this brief names them.

## File ownership

| Builder | Item | Owns (existing) | Owns (new) |
|---|---|---|---|
| A | OBD-2 | `Sources/BoardKit/Library.swift`, `Agents.swift`, `BoardFile.swift`, `Tests/AgentTests/ActingTests.swift`, `Tests/BoardKitTests/AttachmentTests.swift` (format number only), `docs/cybersecurity.md`, `docs/cybersecurity-controls.md` | `Sources/BoardKit/BoardHistory.swift`, `Tests/BoardKitTests/BoardHistoryTests.swift`, `docs/50-decisions/2026-12-22-board-history.md`, `docs/75-usertests/2026-12-22-board-history.md` |
| B | OBD-10 | `Sources/BoardKit/Attachments.swift`, `Sources/OpenBoard/AppModel.swift` | `Tests/BoardKitTests/ExportImageTests.swift`, `docs/75-usertests/2026-12-22-export-missing-image.md` |
| C | OBD-15 (write) | none | `docs/75-usertests/2026-12-22-hand-checks-app.md`, `docs/75-usertests/2026-12-22-hand-checks-agent-apps.md` |

No file is in two rows. **The plan expected `Tools.swift` and `Models.swift` for OBD-2.** Neither is needed: recording happens in `Library.acting(as:)`, and the new type has its own file. `InspectorView.swift` is not touched. **One departure from the plan:** its step 4 gives the two security docs to the lead. Builder A owns them here, because OBD-2 asks for W6 to be updated in the same commit.

**Lead only, after the wave:** `docs/README.md`, `docs/60-plans/README.md`, `docs/75-usertests/README.md`, `docs/50-decisions/README.md`, the plan file, `README.md` (item 4 above), and any line OBD-10 needs in the security docs.

## Order

One build wave: A, B and C share no file and can run at once. B keeps the signature of `Store.export`, because `AttachmentTests.swift` (A's file) calls it. A keeps the signature of `Library.data(only:version:images:)`, because `Store.export` (in B's file) calls it. Merge A, then B, then C, running `swift test` after each.

## Builder A: OBD-2

**Where records are made.** In `acting(as:)`, after `archiveMissing`: compare the projects, lanes, labels and modules with `before`. Add at most one record per project and kind (lanes, labels, modules) that differs. So one `set_lanes` call gives one lanes record, however many steps it took inside. A project that did not exist before gets none. A call that changes nothing adds none.

**What a record holds** (`BoardChange`): its own id, project id, time, agent name, kind, and:

- lanes: the whole lane list of the project before and after (ids, names, statuses, order).
- labels and modules: the old and new value of each one that differs (no old value when it was created).
- for a lanes record, each item whose lane, order, status, completion date or claim the change altered, archived items too, with those values before and after.

**Item history.** When lanes changed, each item whose status or claim changed and got no `status` or `agent` entry from that call gets one, so the inspector shows it: lane names when the lane changed, status titles when only the lane's status did, and the old agent name for a claim that ended. No entry is added twice.

**Keeping records.**

- `deleteProject` (the user's delete) removes that project's records. `repair` drops records of missing projects.
- Under `acting(as:)`, records are only ever added: whatever the change did, those in `before` remain. This includes a change that replaces the whole library.
- `merge` keeps both sides' records, once per id. An import never removes one.
- `data(only:)` writes the records of the exported projects.

**Putting back** (`Library.putBack(_:)` in `BoardHistory.swift`; no tool and no button calls it):

- records go back one at a time, newest first.
- lanes: restores the old list and the recorded items' old values. It refuses, changing nothing, if the project's lanes are no longer as the change left them. An item that has moved or changed since keeps its newer value. Items that arrived since in a lane the change added go to a neighbouring lane, as `deleteLane` does. A lane the change removed comes back with its old id.
- a created label or module: removes it, and refuses while any item carries it.

No agent tool can edit or delete a label or a module. A future tool that can must also record the items it strips.

**Tests that change.** `ActingTests.swift` does **not** go red by itself, because it counts `library.history` only and the new records are elsewhere. It must count both lists, and require the agent's name on both. With that, the `create_label` and `create_module` rows fail until their `history` flag is true. `set_lanes` is already true. The project rows stay false. This replaces the note on the board item. In `AttachmentTests.swift`, `Before format 15.json` and `file["version"] == 15` become 16. The export assertion stays 14.

**Acceptance (`swift test`):**

- **AC-1** Through the tools, `set_lanes`, `create_label` and `create_module` each add exactly the record described, under the agent's name, which is never empty. `create_project`, with or without custom lanes, adds none. A `set_lanes` call that changes nothing adds none.
- **AC-2** After a `set_lanes` call that renames, reorders, changes a status to and from Done, and removes a lane holding live and archived items, one `putBack` of the record alone (no saved copy of the board) restores lane ids, names, statuses and order, and each item's lane, order, status, completion date and claim.
- **AC-3** `putBack` of a label record and of a module record removes the created one. It refuses while an item carries it.
- **AC-4** `putBack` of a lanes record refuses if the lanes changed since. An item moved since stays where it is.
- **AC-5** Every item whose status or claim a `set_lanes` call changed has one item history entry for it, not two.
- **AC-6** Records survive a save and load, an export of the project and its import on an empty board, and the same export imported twice (once each). Importing an export without them removes none.
- **AC-7** An agent change that replaces the whole library keeps every earlier record. The user's delete of a project removes its records.
- **AC-8** A file of format 15 loads, and its first save writes format 16 and `Before format 16.json`. A format 17 file is refused and left untouched.
- **AC-9** The acting guard counts both lists, as described above.
- **AC-10** `docs/cybersecurity.md` marks W6 closed with the commit, says what the records hold and that they are not shown, and says the library format is two above the export format. The controls file matches.
- **AC-11** The user test script covers, on sample data: an older file upgraded on first save, a `set_lanes` call sent to the server with `OPENBOARD_DATA` set, the new entries in an item's History tab, and the refusal of a higher-numbered file, as in the [newer-file script](../75-usertests/2026-12-22-newer-file-message.md) (no older build is needed).

## Builder B: OBD-10

**Design.** `Store.export` gains a callback parameter with a default, called once for each image left out, with its item. An image is left out if its file cannot be read, or if import would refuse it (wrong content for its format, or over 25 MB). The export is still written: a backup with a gap is better than none. `AppModel.export` collects the calls and, after a successful write, shows one alert through `errorMessage`: how many images are missing, their item references and names (the first ten, then "and N more"), and that the file was saved without them. The alert's existing title is "Something Went Wrong"; keep it and `RootView.swift` as they are.

**Acceptance:**

- **AC-12** (`swift test`) With one image file deleted, one unreadable and one with wrong content, the export succeeds, reports exactly those three with their items, and holds every other image.
- **AC-13** (`swift test`) With every image good, nothing is reported. An export of one project reports only its own images.
- **AC-14** `swift build` succeeds and the existing export tests pass unedited by B.
- **AC-15** The user test script covers, on sample data: export all and export one project with a missing image (alert names it, file exists), and a clean export with no alert.

## Builder C: OBD-15, the two scripts

Both follow [documentation.md § User tests](../00-project/documentation.md#user-tests): each step has its **Expect**, a result table at the end, sample data only, and no branch name fixed, because they run on the final build.

**Acceptance (read by the reviewer):**

- **AC-16** The app script covers: dragging a card within a lane, to another lane, to Done and back, and several cards at once; dropping an image from Finder and from another app; pasting one; a refused non-image; Quick Look by click, arrows and Esc; and the notes editor when the app loses focus with unsaved text, including an agent change to the same notes meanwhile (sent to the server with `OPENBOARD_DATA`).
- **AC-17** The agent script has Claude Code, the Claude desktop app and Antigravity each read and change a sample board, and checks the name in the history, a `set_lanes` call and a refused delete (archived instead).
- **AC-18** The agent script protects the real board: Julian first turns off each app's real OpenBoard entry, adds one under another name with `OPENBOARD_DATA` set, and checks that only the sample projects are listed **before** any change. It ends by removing the sample entry and turning the real one back on. Editing those apps' settings is Julian's step; no agent does it. The script says not to copy, paste or commit what else those settings files hold, because they may hold keys.
- **AC-19** The settings syntax for each of the three apps is checked against that app's current documentation, and the source noted. Where it cannot be checked, the script says so.

## Test plan

- **Unit and integration:** the two new test files and `ActingTests.swift`, with `swift test` outside the command sandbox.
- **End to end:** no browser journey exists. The four hand scripts above cover the changed behaviour; the server side is covered in `Tests/AgentTests/`.
- **Full check before the merge request:** `swift test`, `./build.sh` in the wave worktree (never the main checkout), `node scripts/check-doc-links.mjs`, `node scripts/check-secrets.mjs`, and the check by eye for public content.

## Risks

- **A format change cannot be undone without losing later work.** The `Before format 16.json` copy is the way back.
- **Wave 1 has not been checked by hand** (per the plan). If it is still unchecked when wave 2 is installed, two waves land at once on the real board.
- **Records grow without a cap.** A lanes record holds every item it touched. OBD-8 must cap `board_history` as well as item history.
- **An import can bring records that do not match the board.** `putBack` then refuses or skips; `repair` still runs on the result.
- **Your own lane edits block `putBack`** of earlier agent lanes records (Needs Julian, item 3).
- **The acting guard is still a proxy** (see wave 1).
- **Later tasks.** OBD-20's comment fix is now "format 16". OBD-14 and OBD-18 build on this wave's files.

## Done means

- AC-1 to AC-19 hold on the wave branch's final commit, and the full check passes.
- No file outside the ownership table changed, apart from the lead's list.
- The plan's task table names the files as above, and the board items carry the commits.

## Open questions

The four under Needs Julian.
