# Make it solid, wave 1: scope brief

2026-12-22 · Status: proposed (scope brief for wave 1 of the [accepted plan](2026-12-22-make-it-solid.md); the wave 1 threat model's requirements are folded in). Built on `fix/solid-wave-1`, merged (69883c3) and checked by hand by Julian (reported 2026-12-22): see [As built](#as-built)

## Needs Julian

Nothing here drifts from the [north star](../00-project/north-star.md). Two choices are Julian's. The build takes the default named and goes on.

1. **Advice when the data file cannot be read at all (OBD-1 meets OBD-6).** The plan says a load failure that is not "newer file" keeps the backup advice. OBD-1 adds a new failure: the file is there but cannot be read (a permission or disk error). Telling the user to put back a backup then would replace a good file with an older one. **Default taken:** backup advice only when the file itself is damaged; the newer-file case says to reopen the newer app; every other failure says the file is unchanged, shows the reason, and gives no backup advice.
2. **The stand-in name for an agent with no usable name (OBD-3).** Julian chose a stand-in over a refusal. The wording is open. **Default taken:** `unnamed agent`, for a missing name too (today a missing name becomes `agent`). It is one constant.

## Goal

Build the eight wave 1 items (OBD-1, 3, 4, 6, 7, 11, 12, 13) with seven builders who share no file, so the build gate and the acting guard are in place before wave 2.

## Why

These are the data-loss and who-did-it gaps from the [codebase scan](../10-research/2026-12-22-codebase-scan.md) (M1, M3, M7, M9, M10, M14) and north star measures 1, 3, 4, 7, 8 and 10. Non-goals: no new feature, no README change (it waits for Julian's wording, D5), no size limit or name length cap (Julian's numbers, D1), no history for lanes, labels or modules (wave 2), no change to `Agents.swift`.

## Risk tier

**High.** The wave touches who an agent is recorded as, deletion in the app, reading and saving the one data file, and the build gate in front of the real board. The full High set of checks applies: threat model (done), builders, test engineer, security assessor, docs engineer, independent reviewer, then the full check on the final commit.

**Data and security impact.** All data stays on the Mac. There are no roles, tenants, sign-in or AI calls. The boundaries touched are who an agent is recorded as, the user's deletes, the data file, and the build gate. The wave 1 threat model carries the rest.

## Rules for every builder

- **No network API. No key, token or password.** No new dependency; `Package.swift` is not edited (new source and test files are found without it).
- **Never-line 2:** no agent change without a record, and none recorded as the user's. **Never-line 3:** every save goes through `Store.edit`; every agent write goes through `Library.acting(as:)`. No seam or helper in this wave adds a second save path. **Never-line 7:** tests and live checks use a temporary folder, or `OPENBOARD_DATA` set to one with `Tests/BoardKitTests/Fixtures/sample-data.json` copied in as `Library.json`. No test uses `Store.standard` (none does today; keep it so). Nobody reads or writes the real board.
- Work only in your own worktree and branch. Never run `./build.sh` in the main checkout, never use `--open`, never touch the main checkout's `dist/`.
- `swift build` and `swift test` start a sandbox of their own. Run them with the command sandbox off.
- Edit only the files you own (table below). A need outside them goes in your hand-back, not in a commit. Each new test file is self-contained: its own private helpers and a suite name no other file uses.
- Write the failing test first, see it fail for the stated reason, then fix. Never weaken an existing test.
- No new feature. Public repository: no personal detail, home-folder path or real board data. Nothing is pushed.
- UI work uses `@ViewState` from `Sources/OpenBoard/Support.swift`, system dialogs, and no glass on content.

## File ownership

| Builder | Item | Owns (existing) | Owns (new) |
|---|---|---|---|
| A | OBD-12 | `build.sh`, `docs/00-project/conventions.md` | none |
| B | OBD-13, OBD-3 | `Sources/openboard-mcp/Tools.swift`, `Sources/openboard-mcp/Server.swift` | `Tests/AgentTests/ActingTests.swift`, `Tests/AgentTests/AgentNameTests.swift`, `docs/50-decisions/2026-12-22-agent-with-no-name.md` |
| C | OBD-1 | `Sources/BoardKit/Store.swift` | `Tests/BoardKitTests/StoreReadErrorTests.swift` |
| D | OBD-6 | `Sources/OpenBoard/RootView.swift`, `Sources/BoardKit/BoardFile.swift`, `Sources/OpenBoard/AppModel.swift` (`loadFailure` and `refresh` only), `Sources/BoardKit/Library.swift` (the `BoardError` struct only) | `Tests/BoardKitTests/LoadFailureTests.swift`, `docs/75-usertests/2026-12-22-newer-file-message.md`, `docs/50-decisions/2026-12-22-load-failure-advice.md` (status proposed) |
| E | OBD-7 | `Sources/BoardKit/Markdown.swift`, `Tests/BoardKitTests/MarkdownTests.swift` | none |
| F | OBD-11 | `Sources/OpenBoard/ItemSheets.swift`, `Sources/OpenBoard/AttachmentViews.swift`, `Sources/OpenBoard/ProjectSheets.swift`, `Sources/OpenBoard/BoardView.swift` | `Sources/OpenBoard/DeleteConfirmation.swift`, `docs/75-usertests/2026-12-22-ask-before-delete.md` |
| G | OBD-4 | `Sources/OpenBoard/InspectorView.swift`, `Sources/BoardKit/Agents.swift` (no edit expected) | `Sources/BoardKit/NotesDraft.swift`, `Sources/OpenBoard/NotesDrafts.swift`, `Tests/BoardKitTests/NotesDraftTests.swift`, `docs/75-usertests/2026-12-22-notes-failed-save.md` |

No file is in two rows. **Lead only, after the wave:** `docs/cybersecurity.md`, `docs/cybersecurity-controls.md`, `docs/README.md`, `docs/60-plans/README.md`, `docs/75-usertests/README.md`, `docs/50-decisions/README.md`, `README.md`, the plan file, and the one-line swap in `AppModel.requestDelete` (see F).

### Clashes found and how they are resolved

- **`AppModel.swift` had three claimants.** D needs it for a typed load failure. F's shared delete check should replace the copy in `requestDelete`. G needs a home for a draft that outlives the view. **Resolved:** D owns it. F puts the shared check in its own new file, and the lead swaps the one line in `requestDelete` after both branches are merged. G keeps drafts in its own new app file.
- **`Library.swift` (new to the wave).** A typed "newer file" error needs a field on `BoardError`, which lives there. A new error type instead would break `rejectsOtherFiles` in `Tests/BoardKitTests/LibraryTests.swift`, which no builder owns. **Resolved:** D owns `Library.swift` for the `BoardError` struct only (its first lines). No other builder needs the file.
- **`BoardView.swift` (new to the wave).** "Delete Lane" in the lane menu (about line 153) deletes with no question. The scan named only the settings sheet. **Resolved:** F owns it.
- **`Agents.swift`.** G owns it and is expected not to edit it: `mergeText` stays where it is and the new type calls it. B must not touch it, so the name rule lives in `Tools.swift`.
- **`Tests/AgentTests/ServerTests.swift`.** Its `Desk` helper is private. **Resolved:** B's new test files carry their own small helper. The file is not edited.
- **Plan file lists to update (lead):** D gains `AppModel.swift`, `Library.swift`, a test file, a user test script and a decision record; F gains `BoardView.swift` and `DeleteConfirmation.swift`; G gains `NotesDrafts.swift` and a user test script; B gains the decision record.

## Builder A: OBD-12, the build runs the tests

**Goal:** `./build.sh` cannot replace the app unless the tests pass and every build step succeeds.

**Design (`build.sh`).** Today the script runs `rm -rf "$app"` before the copies and the two `codesign` calls, so a late failure leaves no app, or half of one, where three agent apps expect the server. Change the order:

1. Run `swift test` first, with `OPENBOARD_DATA` set to a new temporary folder for that step only.
2. Build both products as now.
3. Assemble and sign the bundle in a staging folder inside `dist/` (same volume).
4. Swap it into `dist/OpenBoard.app` by rename as the last step. Remove the staging folder on any failure.

No flag skips the tests. `--open` still works and still runs after the swap. Do not change what goes into the bundle.

**Acceptance (commands, in A's own worktree, sandbox off):**

- **AC-1** With the tests green, `./build.sh` exits 0 and `dist/OpenBoard.app` holds both signed binaries.
- **AC-2** With one failing test added (not committed), `./build.sh` exits non-zero, and a checksum over every file in `dist/OpenBoard.app` is the same before and after.
- **AC-3** With a stub `codesign` that exits 1 placed first in `PATH`, `./build.sh` exits non-zero, the same checksum is unchanged, and no staging folder is left.
- **AC-4** `build.sh` has no option or variable that skips the test step, and the test step sets `OPENBOARD_DATA` to a temporary folder.
- **AC-5** The command table in `conventions.md` says `./build.sh` runs the tests first and makes no app if one fails.

## Builder B: OBD-13 and OBD-3, the acting guard and the agent's name

**Goal:** a test fails when a tool saves without `Library.acting(as:)`, and no agent change is ever recorded or shown as the user's.

**OBD-13 design.** History cannot be the signal: label, module, lane and project writes leave none until wave 2. The signal is one that every save has.

- **Seam (`Tools.swift`, in `write`):** a counter, readable by tests, that goes up only when a change has run inside `acting(as:)` and been saved. It adds no save path.
- **Test (`ActingTests.swift`):** a table with one row per tool name: a set-up and one valid call, on a board in a temporary folder.
  - The table's names must equal the names in `Tools.all`. A tool added without a row fails the test.
  - For a tool with `reads == false`: the bytes of `Library.json` must change (or the row proves nothing), and the counter must go up by exactly one.
  - For a tool with `reads == true`: the bytes must not change and the counter must not move.
- **How it fails:** a tool that calls `store.edit` directly changes the bytes and leaves the counter alone.
- **That `write` still acts:** for every tool that leaves item history, the new entries carry the agent's name. Known limits: label, module, lane and project tools leave no history, so they have no such proof until wave 2; and a tool that both uses `write` and saves directly would pass. The review covers both.
- **Delete tests:** in the same file, `delete_item` and `delete_project` answer with a message that contains "archived", the thing is still on the board as archived, and a second call changes nothing.

**OBD-3 design (`Tools.swift`; `Server.swift` only if needed).** A missing name already becomes the default at `Tools.swift:10`. The hole is a name that is sent but empty (`Server.swift:53` and `:57`): `acting(as: "")` records the change as the user's and lets it merge into the user's typing entry, and `claim_item` with an empty name releases the claim. Also, `get_item` shows an empty actor as "the user" (`Tools.swift:147`), so an agent named "the user" looks the same.

- Make `agent` settable only through one setter in `Tools.swift`. Both `Server` paths go through it.
- The setter cleans the name: control and invisible format characters go, runs of white space and line breaks become one space, the ends are trimmed. A cleaned name that is empty, or equals "the user" in any letter case, is not usable.
- A usable name is taken. An unusable one keeps the earlier usable name, or the stand-in if there has been none. A name is never refused and no call fails because of it. No length cap.
- Claims: remember the name each claim was made under, so a name change in mid-session does not lock the agent out of its own claim. Another agent's claim is still refused.
- Write the decision record: Julian chose the stand-in (D3 a); the wording is proposed.

**Must not change:** tool names, arguments and answers; the protocol handling; `Agents.swift`.

**Acceptance (`swift test`):**

- **AC-6** The acting test passes, and fails when a bypass is planted (a tool that calls `store.edit` directly; shown once by the test engineer, not committed).
- **AC-7** The table check fails when a tool is added to `Tools.all` without a row.
- **AC-8** The delete tests pass as described.
- **AC-9** Through both the handshake (`initialize`) and the `_meta` form, with each of these names: missing, empty, spaces only, a zero-width character only, two lines, and "The User": after a write by each tool that leaves item history, no new entry has an empty actor, `get_item` with history never shows "the user" for it, and `claimed_by` is never empty after `claim_item`. A two-line name is recorded as one line.
- **AC-10** The user saves notes; an unnamed agent then rewrites them. The history holds two entries, and the user's is unchanged.
- **AC-11** A real name followed by an empty one keeps the real name.
- **AC-12** An agent claims an item, its name changes, and it claims again: not refused. A second server is still refused. An unnamed agent's `claim_item` shows the stand-in in `claimed_by`.

## Builder C: OBD-1, a read error is not an empty board

**Goal:** only "the file does not exist" means an empty board; any other error stops the load and the save.

**Likely trigger (from `Store.swift`).** `version()` wraps the file look-up in `try?`, so every error becomes "no file yet". `load` then returns an empty board. In `edit`, `backUp()` asks `fileExists`, which is also false on an error, so the same fault skips the backup before the write. The likely real trigger is a permission error (the folder or a parent is not searchable, or a sandbox denies the look-up) or a disk error on an outside volume named by `OPENBOARD_DATA`.

- **Red today, no seam needed:** a temporary folder with a saved board, then `chmod 000` on that folder (put back in `defer`). `load` returns an empty board; it must throw. Require a user who is not root.
- **To be proven by the builder:** the overwrite. With a real permission fault `edit` already stops at the lock, so reaching the overwrite needs the look-up to fail while the write works. Add an internal look-up seam on `Store` (default: the real file system; the public `init(folder:)` is unchanged) and have a test fail the look-up with an I/O error, on the first call and again on a later call. Record in the hand-back whether the test was red before the fix.

**Design (`Store.swift`).** `version()` throws a `BoardError` with a plain message for any error other than "no such file". `backUp()` and `keepOriginal` use the same checked look-up. After a successful write, a failed look-up must not turn the save into a failure (an agent would retry and add its note twice): leave the version unknown so the next load reads the file again.

**Must not change:** the lock, the atomic write, the backup file names and count, `Store`'s public API.

**Acceptance (`swift test`, `StoreReadErrorTests.swift`):**

- **AC-13** With the folder unreadable, `load` throws and `edit` throws; after access is put back, the file's bytes are the same and `Backups/` holds nothing new.
- **AC-14** With the seam failing the look-up (first call; then only the backup's call), `edit` throws, the bytes are the same, and the change closure's result is not saved.
- **AC-15** A folder with no file still loads as an empty board, and the first `edit` creates the file.
- **AC-16** With the seam failing only the look-up after the write, `edit` returns normally, the file holds the change once, and the next `load` returns it.

## Builder D: OBD-6, the right advice for each load failure

**Goal:** the load-failure screen picks its advice from the kind of error, never from message text.

**Design.**

- `Library.swift`: `BoardError` gains a `kind` (ordinary refusal by default, newer format, damaged file). The initialiser keeps working unchanged for every existing caller.
- `BoardFile.swift`: the two throws in `BoardFile.init(from:)` set the kind ("not an OpenBoard file" is damaged; the version guard is newer format). The messages state the fact only: they also show in the import alert and in an agent's answer, where "reopen the app" would be wrong. Add a small public value, `LoadFailure`, made from any error: its kind, the message, and the advice text. A `DecodingError` counts as damaged. Anything else is "other".
- `AppModel.swift`: `loadFailure` holds a `LoadFailure`, not a `String`. `RootView.swift`: `LoadFailureView` shows its advice and message.
- Advice: **newer** says the board was saved by a newer OpenBoard, the file is unchanged, quit this copy and open the newer one; it never mentions a backup. **Damaged** keeps today's backup advice. **Other** says the file is unchanged and shows the reason, with no backup advice (see Needs Julian).

**Must not change:** the format numbers, the version guard, the import path's behaviour, the delete dialogs in `RootView.swift`.

**Acceptance:**

- **AC-17** (`LoadFailureTests.swift`) A file with a higher version gives kind newer, and its advice does not contain "backup" in any letter case. The file's bytes are unchanged.
- **AC-18** A file of nonsense and a file that is not an OpenBoard file give kind damaged, with the Backups advice.
- **AC-19** An ordinary `BoardError` and a file-system error give kind other, with no "backup" in the advice.
- **AC-20** Every existing test passes unedited, `rejectsOtherFiles` included.
- **AC-21** The user test script covers the newer-file screen and the damaged-file screen on sample data.

## Builder E: OBD-7, Markdown patterns that stay fast on one long line

**Goal:** no line shape makes `Markdown.blocks` slow, and nothing it reads changes.

**Design (`Markdown.swift`).** The heading pattern at line 73 backtracks through a lazy group. The fence pattern (line 63, and again in `startsBlock` at line 127) looks as if it backtracks on a long run of `~` that ends in a backtick: reasoned, not timed, so AC-25 is to be run before the fix to prove it. `startsBlock` also has its own heading test (`^ {0,3}#{1,6}(\s|$)`), which must keep agreeing with the main one. Replace each with a short anchored prefix match plus plain string work for the rest (trim, then drop a closing run of `#` that follows white space). Check the other patterns in the file by reasoning and by the timing test; change only those that need it.

**Acceptance (`swift test`, `MarkdownTests.swift`):**

- **AC-22** Every existing Markdown test passes unedited.
- **AC-23** The test file keeps the old patterns as the reference: the heading pattern, the fence pattern, and the heading test in `startsBlock`. For a table of short lines, old and new agree on heading or not, level and text, and on fence or not, both as a first line and as a line that follows a paragraph. The table includes `#`, `# #`, `# a #`, `# a#`, `# a # b`, `#a`, a tab after the `#`, seven `#`, four leading spaces, and fences with a language word, a backtick after `~~~`, and trailing text.
- **AC-24** A heading line of 50,000 characters is read in under one second (a test bound, not a product limit; the old code took about 3 seconds at 8,000).
- **AC-25** For each shape (a run of spaces, a run of `#`, a run of `~` ending in a backtick, each after `# ` and alone), four times the length takes under eight times the time, best of three runs.

## Builder F: OBD-11, ask before every permanent delete

**Goal:** every delete or remove in the app asks first when "Ask before deleting" is on or has never been set.

**Design.**

- `DeleteConfirmation.swift`: the one shared check (the setting, where unset means ask; `bool(forKey:)` alone would read unset as off) and one small reusable way to ask: a dialog that names the thing, with a destructive button and Cancel as the default, so Return does not delete.
- The dialog is attached inside each sheet's own view. The existing dialogs sit on the root view and are assumed not to show over a sheet.
- Seven sites: the archived item in `ItemSheets.swift:96`; link and image in `AttachmentViews.swift:63` and `:135`; lane, label and module in `ProjectSheets.swift:181`, `:217`, `:248`; "Delete Lane" in `BoardView.swift:153`. Each runs the same edit as today after a yes, and at once when the setting is off.
- `AppModel.requestDelete` keeps its own copy of the check until the lead swaps it for the shared one.

**Must not change:** what each delete does, undo names, the item and project dialogs in `RootView.swift`.

**Acceptance:**

- **AC-26** `swift build` succeeds, and a search of `Sources/OpenBoard` finds no delete or remove action in F's files that skips the shared check.
- **AC-27** The user test script has, for each of the seven sites: setting on, the dialog names the thing, Cancel keeps it, Delete removes it; setting off, it goes at once.
- **AC-28** The script also checks: the dialog shows over the Archived Items sheet and over Project Settings; Return does not delete; and one refusal (the last lane cannot be deleted).

## Builder G: OBD-4, typed notes survive a failed save

**Goal:** the notes draft logic lives in BoardKit under test, the merge runs inside the locked edit, and a failed save loses nothing.

**The fault (`InspectorView.swift`, `commit` at about line 163).** The merge is worked out before the lock, against the app's copy. After the save, `(notes, savedNotes) = (merged, merged)` runs even when the save failed, so the next commit sees "nothing typed" and takes the saved text.

**New type: `NotesDraft` (`Sources/BoardKit/NotesDraft.swift`), a public value.**

| API | Does |
|---|---|
| `init(saved:)` | Starts with `typed` and `base` both the saved notes. |
| `typed` (read and write) | What the editor shows. |
| `base` (read only) | The saved notes the typing started from. |
| `isUnsaved` | `typed != base`. |
| `takeIn(_ saved:)` | A save made elsewhere: merges with `mergeText`, then moves `base` (today's `takeIn`). |
| `commit(to:save:)` | Saves the typing to one item. `save` is given the change to run inside one locked edit and returns whether it was saved. The change reads the item's newest notes, merges with `mergeText`, and updates the item. |
| `retry()` | Clears the failed mark, for when the editor opens again. |

Rules for `commit`: nothing to do when `typed == base`. On success, `typed` and `base` both become the merged text. **On failure neither `typed` nor `base` moves** (moving `typed` alone would add an agent's note twice on the retry), and the draft marks that text as failed. While `typed` still equals the failed text, `commit` does not try again; it tries again once the text changes or after `retry()`. That stops a failed save from looping alerts through focus changes.

**What stays in the view (`InspectorView.swift`):** the editor bound to `typed`, focus, the one-second timer, when `commit` is called, and the title logic. The view calls `draft.commit(to: item.id) { model.edit("Edit Notes", $0) }`, so every save still goes through `AppModel.edit` and `Store.edit`. The title is saved by the same `commit()` and has the same alert loop: gate it the same way in the view (call `model.edit` for its result, and do not retry the same failed title until it changes). `mergeText` and the clash rule (an addition at the end is kept; otherwise the last save wins) do not change.

**Outliving the view (`Sources/OpenBoard/NotesDrafts.swift`):** a small main-actor holder of unsaved drafts by item id, reached as a static in that file (the view's initialiser cannot read the environment, and the files that could inject one belong to others). The view writes its draft there while it is unsaved, removes it on a successful save, and on opening takes a held draft (then `takeIn` the item's current notes and `retry()`). A change of selection, or the load-failure screen, then no longer destroys typed text. The holder is in memory only; quitting is OBD-22 in wave 3.

**Acceptance (`swift test`, `NotesDraftTests.swift`, saving through `Store.edit` in a temporary folder):**

- **AC-29** After a failed save, `typed` and `base` are as before. A later successful `commit` stores what was typed.
- **AC-30** An agent appends a note the draft has not seen; `commit` keeps both the typing and the note. After a failed save and a retry, the note is in the saved text exactly once.
- **AC-31** An agent rewrites the notes (not an addition); `commit` saves the typing: the last save wins.
- **AC-32** After a failed save, a second `commit` with the same text does not call `save`; after a change to the text, or `retry()`, it does.
- **AC-33** `swift build` succeeds, and `InspectorView.swift` no longer calls `mergeText` itself.
- **AC-34** The user test script covers: type, make the sample folder read-only, see one alert (also when the title was edited) and the text still there; select another item and come back, the text is there; replace the sample `Library.json` with nonsense, then put it back, and the text is there after the load-failure screen; put access back, the text saves once.

## Test plan

- **Unit and integration:** the new test files above, run with `swift test`. Every acceptance line marked `swift test` is a test that fails before its fix.
- **End to end:** there is no browser journey in this app. The three hand scripts in `docs/75-usertests/` cover the changed screens, on sample data through `OPENBOARD_DATA`. The agent side is covered by the server tests in `Tests/AgentTests/`.
- **Full check before the merge request:** `swift test`, then `./build.sh` in the wave branch's worktree (never the main checkout), then `node scripts/check-doc-links.mjs` and `node scripts/check-secrets.mjs`.

## The lead, after the wave

1. Merge each task branch alone into the wave branch and run `swift test` after each.
2. Swap `AppModel.requestDelete` to F's shared check.
3. Write the shared files: the two security docs (close W7; note the long-line half of W10; record M1, M7, M9 and M14 as closed), the three README indexes, the decision record's row, and the plan's file lists.
4. Add one step for the "cannot read" screen to the newer-file script, if Julian accepts the default above.

## Done means

- AC-1 to AC-34 hold on the wave branch's final commit.
- `swift test` passes, and `./build.sh` in the wave worktree runs it first.
- `node scripts/check-doc-links.mjs` reports 0 broken and the secret scan passes.
- No file outside the ownership table changed, apart from the lead's list.

## Tasks

One task per row of the file-ownership table, all in wave 1, with no dependency between them. Status: merged (69883c3). The plan's task table carries the commits.

## As built

Built on `fix/solid-wave-1`. Merged into main as 69883c3. Julian has completed the hand checks (reported 2026-12-22); the scripts' result tables are not filled in. The text above is the brief as written.

| Builder | Branch tip | Files changed |
|---|---|---|
| A | 9c84243 | as in the table above |
| B | 8ffeae1 | as above |
| C | 2d2e564 | as above |
| D | 19fba7b | as above |
| E | 99938a0 | `MarkdownTests.swift` and `Markdown.swift` |
| F | 96a924f | as above |
| G | d039319 | as above, without `Agents.swift` |

- The lead's `requestDelete` swap in `AppModel.swift` is 9c67ac0.
- The review follow-up 193ff99 crossed owner rows: `Library.swift`, `NotesDraft.swift`, `Store.swift`, `InspectorView.swift`, `Server.swift`, `Tools.swift`, `build.sh`, the tests for the name, the read error and the draft, `ServerTests.swift` (which the brief said would not be edited) and two user test scripts. 20676d2 named a branch in one script.
- It added: a box ticked after a failed save is saved; a name with no letter or digit gets the stand-in; a read error shortens the home folder to `~` and tells agents to leave the file alone; `build.sh` keeps the old app if it cannot put it back.
- The lead's step 3 above is superseded: W7 and W10 are partly closed, and M7 and M14 are not recorded as closed because their hand scripts had not been run at the merge.
- **Exception to AC-26:** "Remove Color" in `ProjectSheets.swift` does not ask. It edits a colour value. Open for Julian to decide.
- Follow-ups outside this wave: OBD-25 to OBD-28.

## Risks

- **Timing tests can flake** on a busy Mac (AC-24, AC-25). The bounds leave a wide margin; if one flakes, widen the margin, never remove the test.
- **`chmod` tests do nothing for root** (AC-13). The test requires a non-root user.
- **Dialogs over sheets** are proven only by hand (AC-28). **The acting guard is a proxy:** it does not catch a tool that saves twice.
- **Old history entries** with an empty actor cannot be corrected. **Look-alike names:** only "the user" is replaced; other names that read like a person cannot be listed.
- **The stand-in changes one behaviour:** an agent that sent no name was `agent` and becomes `unnamed agent`. A claim it holds from before shows as another agent's.
- **A failed save stays unsaved** until the text changes or the item is opened again, and is lost on quit (OBD-22).
- **After the install,** the app and the three agent apps must be reopened, or they keep running the old server.

## Open questions

- The two choices under Needs Julian.
- `PROPOSAL:` to julian: in wave 2, when OBD-2 owns `Agents.swift`, make `Library.acting(as:)` itself refuse to record under an empty name, so the rule holds for any future caller and not only for `Tools.swift`.
- `PROPOSAL:` to julian: set a name length cap with the other limits in D1 (OBD-8).
