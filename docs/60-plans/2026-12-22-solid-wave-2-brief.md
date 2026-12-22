# Make it solid, wave 2: scope brief

2026-12-22 · Status: proposed (scope brief for wave 2 of the [accepted plan](2026-12-22-make-it-solid.md)). The wave 2 threat model's must-haves are folded in (AC-26 to AC-35). Built and merged (ee9547d, 2026-12-23); none of its hand scripts has been run. Julian waived the Claude Security scan for this merge (2026-12-23) and accepted, by merging, that the agent-app script keeps Claude Code's real entry in settings and skips it with `--strict-mcp-config` (departs from AC-18)

## Julian's decisions (2026-12-22)

Answers as relayed by the lead.

1. **The records are shown in the app.** He picked "Yes, show them"; the lead reports he was told this adds a new screen against the no-new-features rule.
2. **An agent creating, archiving or restoring a project is recorded** in this wave, in format 16.
3. **Your own lane, label, module and project changes are not recorded** (default). So after you rename or reorder a lane, Put back refuses the earlier agent lanes records of that project until you restore the lanes by hand.
4. **`README.md` is not touched by the build** (default). It says format 15; the lead shows you the old and new line and edits it only on your yes.

## Needs Julian

Nothing. Both points were answered by Julian on 2026-12-22: each record gets a **Put back** button, and the [north star](../00-project/north-star.md) now names the Agent Changes window as the one new feature of this phase.

## Goal

Build OBD-2 (agents' lane, label, module and project changes are recorded, shown in the app and can be put back), OBD-10 (an export says which images it left out) and the writing half of OBD-15 (two hand-check scripts).

## Why

These close scan gaps M2 and M13 and serve north star measures 2, 6 and 11. Non-goals: no new screen beyond the one Julian asked for; no new tool or tool argument; no history for the user's own board changes; no size cap on history (OBD-8); no notice on import (OBD-23); no import warning (OBD-5); running the hand checks (wave 5).

## Risk tier

**High.** The wave changes the file format, the history, the path every agent write goes through, and export, and adds a screen that changes the board. Checks: threat model, builders, test engineer, security assessor, docs engineer, independent reviewer, then the full check on the final commit.

**Data and security impact.** All data stays on the Mac. There are no roles, tenants, sign-in or AI calls. The library file gains a list of records that hold project, lane, label and module names, item ids and agent names. Exports carry that list for the exported projects.

## Decision: format 16

OBD-2 needs a new file format number. Read from the code:

- A history entry must name an item. `Change.init(from:)` requires `task_id`, so an entry without one fails to decode, and the file reads as damaged, which advises putting back a backup.
- `Library.data()` keeps only entries whose item exists, so a save drops any other.
- `BoardFile` writes only the keys it knows, so a format 15 copy would also silently drop a new list.

So `BoardFile.current` becomes 16 and the records go in a new list, `board_history`, with a new type. `history` and `Change` do not change. Builder A writes the decision record for the format.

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
| D | OBD-2 (the window) | `Sources/OpenBoard/OpenBoardApp.swift` | `Sources/OpenBoard/BoardHistoryView.swift`, `docs/75-usertests/2026-12-22-agent-changes-window.md`, `docs/50-decisions/2026-12-22-board-history-view.md` |

No file is in two rows. **The plan expected `Tools.swift` and `Models.swift` for OBD-2.** Neither is needed: recording happens in `Library.acting(as:)`, and the new type has its own file. `InspectorView.swift` is not touched. **One departure from the plan:** its step 4 gives the two security docs to the lead. Builder A owns them here, because OBD-2 asks for W6 to be updated in the same commit.

**Lead only, after the wave:** `docs/README.md`, `docs/60-plans/README.md`, `docs/75-usertests/README.md`, `docs/50-decisions/README.md`, the plan file (adding D and Julian's exception), `README.md` (item 4 above), and any line OBD-10 needs in the security docs.

## Order

Three steps. Step 1: A1, B and C share no file and run at once. A is split in two: **A1** does records, format 16, merge and import rules, item history and `ActingTests.swift` (AC-1, 5 to 11, 20, 27, 28, 31, 32, 34 to 37). Step 2: **A2**, a fresh builder from A1's branch, does `putBack`, `summary` and `removes` (AC-2 to 4, 21, 22, 26, 29, 30, 33, 38 to 40). Step 3: D starts from the wave branch after A2 is merged, because it uses A's types. B keeps the signature of `Store.export`, because `AttachmentTests.swift` (A's file) calls it. A keeps the signature of `Library.data(only:version:images:)`, because `Store.export` (in B's file) calls it. Merge A, B and C, then D, running `swift test` after each.

## Builder A: OBD-2

**Where records are made.** In `acting(as:)`, after `archiveMissing`: compare the projects, lanes, labels and modules with `before`. Add at most one record per project and kind (lanes, labels, modules) that differs. So one `set_lanes` call gives one lanes record, however many steps it took inside. A project record is made when a project is new or its `archived` flag changed. A new project gets that record only, none for its lanes. A call that changes nothing adds none.

**What a record holds** (`BoardChange`): its own id, project id, time, agent name, kind, and:

- project: the old and new `archived` flag (no old value when it was created).
- lanes: the whole lane list of the project before and after (ids, names, statuses, order).
- labels and modules: the old and new value of each one that differs (no old value when it was created, no new value when it was removed, with the ids of the items that carried it).
- for a lanes record, only the items whose lane, order, status, completion date or claim the change altered, archived ones too: their ids and those values before and after, never titles or notes. A rename-only change lists none.

Lanes are compared by meaning, as an ordered list of id, name and status, not by order numbers. No record is stored with an empty name or "the user" in any case: it takes `unnamed agent`, held as a constant in BoardKit.

**Item history.** When lanes changed, each item whose status or claim changed and got no `status` or `agent` entry from that call gets one, so the inspector shows it: lane names when the lane changed, status titles when only the lane's status did, and the old agent name for a claim that ended. No entry is added twice.

**Keeping records.**

- `deleteProject` (the user's delete) removes that project's records. `repair` drops records of missing projects.
- After `acting(as:)` the list is exactly `before`'s records, with identical content, plus those `acting` computed, whatever the change did, even replacing the whole library. It is set after `archiveMissing`'s restores and before any `repair`. Records are computed on its early return too, when nothing is missing.
- `merge` keeps the existing records. It takes incoming records only for projects that were not on the board before the merge (AC-36), once per id, also over duplicates inside one file. An import never removes or rewrites one. The incoming file's records of projects it does not hold are dropped before the merge.
- A record with an unknown kind or status, or a missing required field or list, refuses the whole file. No missing list counts as empty.
- `data(only:)` writes the records of the exported projects.

**What builder D uses** (A provides): `Library.boardHistory`; on a record, `id`, `projectID`, `at`, `actor`, `summary` (plain words, naming old and new) and `removes` (names of the lanes, labels or modules that putting it back would remove); and `Library.putBack(_:)`.

**Putting back** (`Library.putBack(_:)` in `BoardHistory.swift`; the window calls it, no tool does). It refuses, changing nothing, when what the record changed is no longer as the change left it:

- records go back one at a time, newest first.
- the record is never trusted. It refuses an empty lane list, duplicate lane ids, a lane or lane id that another project uses, and a missing project. It ignores items that are gone or in another project and never revives one. It clamps numbers and ends with `repair()`. It applies all or nothing.
- every item it moves, or whose status or claim it changes, gets a history entry as the user's. A claim made after the recorded change is never overwritten. The record is kept, and no new record is made. Use dictionary lookups, not nested scans.
- lanes: restores the old list and the recorded items' old values. It refuses, changing nothing, if the project's lanes are no longer as the change left them. An item that has moved or changed since keeps its newer value. Items that arrived since in a lane the change added go to a neighbouring lane, as `deleteLane` does. A lane the change removed comes back with its old id.
- a created label or module: removes it, and refuses while any item carries it.
- a created project: archives it, never removes it. An archived or restored one: flips the flag back.

- a removed label or module comes back with the same id, on the recorded items that are still in the project.

No agent tool can edit or delete a label or a module; those records come from any other change made through `acting(as:)`.

**Tests that change.** `ActingTests.swift` does **not** go red by itself, because it counts `library.history` only and the new records are elsewhere. It must count both lists, and require the agent's name on both. With that, the `create_label` and `create_module` rows fail until their `history` flag is true. `set_lanes` is already true. The `create_project`, `archive_project`, `delete_project` and `restore_project` rows become true too. This replaces the note on the board item. In `AttachmentTests.swift`, `Before format 15.json` and `file["version"] == 15` become 16. The export assertion stays 14.

**Acceptance (`swift test`):**

- **AC-1** Through the tools, `set_lanes`, `create_label` and `create_module` each add exactly the record described, under the agent's name, which is never empty. `create_project`, with or without custom lanes, adds one project record only. A `set_lanes` call that changes nothing adds none.
- **AC-2** After a `set_lanes` call that renames, reorders, changes a status to and from Done, and removes a lane holding live and archived items, one `putBack` of the record alone (no saved copy of the board) restores lane ids, names, statuses and order, and each item's lane, order, status, completion date and claim.
- **AC-3** `putBack` of a label record and of a module record removes the created one. It refuses while an item, archived ones too, carries it, or if it changed since it was made.
- **AC-4** `putBack` of a lanes record refuses if the lanes changed since. An item moved since stays where it is.
- **AC-5** Every item whose status or claim a `set_lanes` call changed has one item history entry for it, not two.
- **AC-6** Records survive a save and load, an export of the project and its import on an empty board, and the same export imported twice (once each). Importing an export without them removes none.
- **AC-7** An agent change that replaces the whole library keeps every earlier record. The user's delete of a project removes its records.
- **AC-8** A file of format 15 loads, and its first save writes format 16 and `Before format 16.json`. A format 17 file is refused and left untouched.
- **AC-9** The acting guard counts both lists, as described above.
- **AC-10** `docs/cybersecurity.md` marks W6 closed with the commit, says what the records hold and where they are shown, that they keep lane and label names, agent names and item ids after a rename or delete, names `board_history` under W10, records that Julian completed the wave 1 hand checks where it now says they are not run, and says the library format is two above the export format. The controls file matches.
- **AC-11** The user test script covers, on sample data: an older file upgraded on first save, a `set_lanes` call sent to the server with `OPENBOARD_DATA` set, the new entries in an item's History tab, and the refusal of a higher-numbered file, as in the [newer-file script](../75-usertests/2026-12-22-newer-file-message.md) (no older build is needed).

- **AC-20** `archive_project`, `delete_project` and `restore_project` each add one project record under the agent's name, and none when nothing changes.
- **AC-21** `putBack` of a created project archives it with its items; of an archived or restored project it flips the flag back. A second `putBack` of any record is refused.
- **AC-22** For each kind of record, `summary` names the old and new value, and `removes` names exactly what `putBack` would remove.

**From the threat model (`swift test`):**

- **AC-26** `putBack` of a crafted record with an empty lane list, duplicate lane ids, another project's lane or lane id, or a missing project is refused and the library is unchanged. Items that are gone or elsewhere are left alone, none is revived, huge numbers are clamped, and the result survives `repair`. This holds for project records too.
- **AC-27** After any `acting(as:)` change, including one that edits or removes records or takes the early return, the earlier records are identical and only computed ones are added.
- **AC-28** Merging a record whose id exists keeps the existing one, also for two equal ids in one file.
- **AC-29** A second identical `set_lanes` adds no record. Two different calls and two `putBack`s, newest first, restore the original by meaning. A second `putBack` of one record changes nothing.
- **AC-30** `putBack` adds a user history entry for every item it moves or whose status or claim it changes, keeps a claim made after the record, and keeps the record.
- **AC-31** A file with an unknown record kind or status, or a missing required field or list, is refused whole and left untouched. Records of projects not in an imported file are not merged. Extreme dates load without a crash.
- **AC-32** `acting(as:)` with an empty name or "The User" records `unnamed agent`, the same text as `Tools.standIn`.
- **AC-33** A removed label and a removed module each get a record with the old value, and `putBack` restores the same id.
- **AC-34** A record holds only items whose values changed, with no title or notes. A rename-only `set_lanes` lists none.
- **AC-35** A one-project export holds no other project's records, and no tool answer returns `board_history`.

**From the second threat check (builder A1 unless marked):**

- **AC-32 also:** the name is normalised once at the start of `acting(as:)`, so item history entries from the same call carry `unnamed agent` too, not only the board records.
- **AC-36** `merge` drops incoming records for any project already on the board before the merge; existing records stay. So a file cannot plant records on your projects. (Default taken by the lead from the security ruling.)
- **AC-37** Two libraries that differ only in `boardHistory` are unequal (undo and the save check depend on it).
- **AC-38** (A2) AC-26 covers labels and modules too: `putBack` refuses when the old and new ids differ, when either belongs to another project, or the id is used elsewhere; it refuses to restore a label whose name is now taken; a lanes record's item values name only lanes in its own old list; completion dates it writes are clamped or refused.
- **AC-39** (A2) `putBack` looks the record up by id in the loaded library and refuses one that is gone or different.
- **AC-40** (A2 for `summary`, D for the view) Record text is drawn verbatim, line breaks and invisible or direction-changing characters are collapsed, and the "by" name has its own place.

The decision record for the format also says: a wave 1 build that imports a wave 2 export drops the records silently, and `Before format 16.json` is written once only.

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
- **AC-17** The agent script has Claude Code, the Claude desktop app and Antigravity each read and change a sample board, and checks the name in the history, a `set_lanes` call, seen in the Agent Changes window, and a refused delete (archived instead).
- **AC-18** The agent script protects the real board: Julian first turns off each app's real OpenBoard entry, adds one under another name with `OPENBOARD_DATA` set, and checks that only the sample projects are listed **before** any change. It ends by removing the sample entry and turning the real one back on. Editing those apps' settings is Julian's step; no agent does it. The script says not to copy, paste or commit what else those settings files hold, because they may hold keys.
- **AC-19** The settings syntax for each of the three apps is checked against that app's current documentation, and the source noted. Where it cannot be checked, the script says so.

## Builder D: the Agent Changes window

**Design.** A second window scene, "Agent Changes", in `OpenBoardApp.swift`. SwiftUI lists it in the Window menu, so `AppModel.swift` and `RootView.swift` are not touched. It should not open at launch. It is one list for all projects, archived ones too, newest first: project name, `summary`, time, "by" name, and a Put back button. Item changes stay in each item's History tab.

Put back runs `model.edit("Put Back") { try $0.putBack(record) }`, so there is one save path, and ⌘Z in the main window undoes it. When `removes` is not empty it asks first through the shared `confirmsDelete`, as every delete does. On a refusal the window shows the reason in its own alert and clears `model.errorMessage`, so the main window does not show it too. When the board cannot be read it shows no buttons. Standard controls only; no glass on the list or its rows.

**The other window's commands.** `AppCommands` acts on the main window's selection whichever window is in front, so in this window ⌘Return would mark an item done and ⌘⌫ would delete one, at once if asking is off. While Agent Changes is in front, the Item and Project menu commands must do nothing to the board.

Text from a record is untrusted: show it as plain text, never as Markdown or a link, and keep long names to a few lines. A record that can no longer go back keeps its button, and pressing it says why. The question before a removal uses the existing dialog, whose button reads "Delete"; its title says what Put back will remove.

**Acceptance:**

- **AC-23** `swift build` succeeds. The window opens from the Window menu and not at launch, lists every record newest first, archived projects' too, and says so when there is none.
- **AC-24** Put back changes the board only through `model.edit`. A refusal shows once, in this window. A put back that removes something asks first when "Ask before deleting" is on.
- **AC-25** The user test script covers, on sample data: each kind of record shown and put back, a refusal, the question before a removal, and an agent-archived project brought back. It also checks that ⌘Return and ⌘⌫ change nothing with this window in front and a card selected, and that an imported record with Markdown in a name shows as plain text. The decision record holds Julian's answer of 2026-12-22 as relayed, and the dated exception.

## Test plan

- **Unit and integration:** the two new test files and `ActingTests.swift`, with `swift test` outside the command sandbox.
- **End to end:** no browser journey exists. The five hand scripts above cover the changed behaviour; the server side is covered in `Tests/AgentTests/`.
- **Full check before the merge request:** `swift test`, `./build.sh` in the wave worktree (never the main checkout), `node scripts/check-doc-links.mjs`, `node scripts/check-secrets.mjs`, and the check by eye for public content.

## Risks

- **A format change cannot be undone without losing later work.** The `Before format 16.json` copy is the way back.
- **The window has no automated test.** Its rules sit in BoardKit, which is tested; the screen is checked by hand.
- **Open: records grow without a cap.** A lanes record holds every item it touched. The number is Julian's; OBD-8 must cap `board_history` as well as item history.
- **Imported records can be put back with a click.** A crafted record that passes AC-26 and matches the board still goes back as if an agent had made it, and can replace lane names, remove a label, or write claims and completion dates from the file.
- **OBD-9 (times in range) must also cover the new type** in `BoardHistory.swift`, not only `Models.swift`.
- **Your own lane edits block `putBack`** of earlier agent lanes records (decision 3).
- **The acting guard is still a proxy** (see wave 1).
- **Later tasks.** OBD-20's comment fix is now "format 16". OBD-14 and OBD-18 build on this wave's files.

## Done means

- AC-1 to AC-35 hold on the wave branch's final commit, and the full check passes.
- No file outside the ownership table changed, apart from the lead's list.
- The plan's task table names the files as above, and the board items carry the commits.

## Open questions

None. Julian answered both points on 2026-12-22 (see [Needs Julian](#needs-julian)).
