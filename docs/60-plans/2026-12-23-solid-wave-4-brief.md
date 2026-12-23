# Make it solid, wave 4: import, refusals, names, history window

2026-12-23 · Status: merged to main (42c8ef7), testing reported passed by Julian (2026-12-23) (his go was "Start fixes for: OBD-5, 28, 21, 35, 31 and the no-number parts of OBD-23", 2026-12-23) · Follows the [wave 3 brief](2026-12-23-solid-wave-3-brief.md) and the [codebase scan](../10-research/2026-12-22-codebase-scan.md)

## Outcome and why

An import says what it will replace or drop before it writes, and can be cancelled. Agents get clear, safe refusals and cannot hide in a blank name. The Agent Changes window stays smooth at 1,000 records. This serves data safety (measures 1, 6, 7), a true record of who did what (3), and agents that work smoothly (4).

**Non-goals:** any size limit or number (OBD-23's limit is Julian's to set; build none, invent none); the title draft on import; names in imported history records; new screens beyond one confirmation dialog.

**Tier: High** (import and export, a changed save and lock path, agent identity, text from files shown to agents and the user). No network, keys, roles, tenants or AI calls. The security assessor adds the threat model before the build; its must-haves join this brief.

## Confirmed by reading the code (nothing was run)

| Item | Finding |
|---|---|
| OBD-5, 23 | `AppModel.importFile` (`Sources/OpenBoard/AppModel.swift:232`) calls `Store.importing` at once. `read(export:)` writes image files (`Attachments.swift:200`) and `merge` replaces any item with the same id. `Library(data:)` ends in `repair()` (`BoardFile.swift:117`), which silently drops duplicate-id items and items of missing projects; nothing tells the user. Items have no `updatedAt`: "newer" can only come from the last history entry |
| OBD-23, clean-up | `removeUnusedImages` (`Attachments.swift:111`) reads `Library.json` and the backups with no lock, so an agent saving an image at that moment can lose its file. `Store.locked` is `private` and a second `flock` in one process waits on itself, so the clean-up must not call `edit` |
| OBD-28 | `NotesDrafts.held` is a static dictionary (`NotesDrafts.swift`). The open `InspectorView` keeps its own `draft` and re-holds it on every change (`InspectorView.swift:168`), so clearing the dictionary alone is undone at once. `mergeText` keeps the typing when the saved notes are not an addition, so an import would be overwritten at the next save |
| OBD-21 | `update_item` refuses archived items (`Tools.swift:228`). `edit_link`, `rename_image` and `attach_image` do not, and the library functions behind them do not either. `attach_image` saves the file before the write (`Tools.swift:298`). Names are spliced into messages in `Names.swift` (lists "Lanes: a, b."), `Tools.swift:469` (the claimer) and `Library.reference` (an imported project key is not validated) |
| OBD-35 | Probed with a script: braille blank U+2800, U+FFFC, a private-use and an unassigned scalar all pass `Tools.introduce` (`Tools.swift:25`) as they are; the Hangul filler and U+2063 are already removed. No Unicode property means "draws blank" |
| OBD-31 | `putBackEffect` (`BoardHistory.swift:514`) copies and repairs the whole library for each row, and `BoardHistoryView.row` calls it in the body, so every redraw does 1,000 of them. Not yet measured |

## Acceptance criteria

`swift test` unless marked (hand). Each test is written first and fails before the fix.

**A, import (OBD-5, OBD-23 part, OBD-28)**

- **AC-1** Choosing a file only decodes it. No image file, `Images` folder, `Backups`, `Library.lock` or board file is made. Cancelling on a new folder leaves it as it was, and the next start opens an empty board, not the missing-file refusal.
- **AC-2** If the file holds items with ids the board has, a dialog says how many (and projects), lists up to 10 as reference and title, marks those whose board copy has a later history entry than the file's copy (else a later `createdAt`), and offers Import or Cancel. Cancel writes nothing. A file that replaces and drops nothing imports at once, as today.
- **AC-3** A test imports over newer work: the preview lists that item as newer.
- **AC-4** The same dialog lists items `repair()` would drop (a repeated id after the first, items of a project not in the file), found on the file as decoded and before `repair()`. Loading the app's own file is unchanged: every existing load test passes unedited.
- **AC-5** Names in the dialog are flattened to one line, cut at 80 and capped at 10 with "and N more" (`BoardChange.cut`); a name with line breaks cannot add lines.
- **AC-6** Image clean-up reads `Library.json` and every backup, and deletes, in one hold of the lock; it never calls `edit`. A test holds the lock from outside and shows nothing is deleted until it is released. No `Library.json`, or a folder that does not exist: nothing deleted, nothing created. A backup that cannot be read still stops it.
- **AC-7** After an import is saved, held drafts for item ids in the imported file are dropped and the open inspector for such an item shows the imported notes and does not write the old typing back; drafts for other items are kept. A cancelled or failed import drops none.

**B, server (OBD-21, OBD-35)**

- **AC-8** `edit_link`, `rename_image` and `attach_image` on an archived item are refused, with the same text as `update_item` ("… is archived. Bring it back with restore_item first."), from one helper. Nothing changes. `attach_image` refuses before it reads or saves anything and again inside the write; a refusal there removes the file it just saved. One test per tool.
- **AC-9** Names taken from the board are quoted in refusals: each flattened to one line (`BoardChange.shown`), cut at 80, wrapped in “ ”, with quote marks inside changed so they cannot end the quote. This covers the project, lane, label, module, link and image names, item references, the "Projects:/Lanes:/Labels:/Modules:/Links:/Images:" lists and the claimer's name. A name with a line break, `”`, `"` and 200 characters gives one line with one pair of marks. Text the agent itself sent is not quoted.
- **AC-10** Tests that hold the old text are updated for the new text only, none weakened: `ServerTests.swift` lines 122, 133, 134, 135, 295, 311 and `ReleaseClaimTests.swift` lines 51 and 115. B lists each change in its hand-back.
- **AC-11** In `Tools.introduce`, a scalar that draws blank counts as a space: whitespace, private-use, unassigned, U+FFFC, U+2800, besides what is already removed. Runs become one space. `user<70 braille blanks>x` is recorded as `user x`; blanks alone give `unnamed agent`; `u<blank>ser` is still refused as the person (only letters and digits are read). A test lists which of the four classes pass today (all four) and fails first for each.

**C, window (OBD-31)**

- **AC-12** Measure first: time, on 1,000 sample records, the rows' put-back counts, `newestBoardChanges` and the summaries. The numbers go in C's hand-back. Only what is slow is changed.
- **AC-13** Put-back counts come from a memo in BoardKit that works out one record only when asked, at most once per board value, and drops everything when the library is not equal to the one it was made for. A test counts the work: 1,000 records read twice work out once each at most; one edit makes the next read work out again; results equal `putBackEffect`.
- **AC-14** No state is written in a view body: each row asks in `.task(id:)`, off the main actor if the measure says so. Existing `putBackEffect` tests pass unedited.
- **AC-15 (hand)** A 1,000-record board opens the window, scrolls and takes a Put back without a stall (judged by eye; stated number is C's measure, not a promise).

**All**

- **AC-16** `swift test` and `./build.sh` (in the wave worktree) pass; no existing test weakened; each hand check has a script in `docs/75-usertests/`.

## Data and security impact

Data stays on the Mac. A hostile import file is read as before, and now only decoded at choice time; it still has no size limit (Julian's number). Text from the file or the board reaches the user's dialog and agents' refusals only flattened, cut and quoted, which lowers, not removes, the injection channel (north star never-line 6). `force` and client names are self-declared: blank folding stops accidents, not a hostile agent. The clean-up now holds the lock while it reads backups, so an agent's save waits a moment; it never takes it twice. No new write path: the import still goes through `Store.edit`.

**Accepted, not fixed here:** names in imported history records take the `Library.recordedName` path unchanged; a typed title draft is not dropped by an import.

## Design

- **A.** `Library(data:)` splits into an internal decode step and `repair()`; the public init is both, so loading is unchanged. A new BoardKit `ImportPreview` (new file) takes the data and the board, uses the decode step, and returns replaced, newer and dropped lists; dropped = raw items not kept, computed by comparing with a repaired copy. It never touches `Store`'s folders. `AppModel` holds the file's `Data` and the preview as `pendingImport`; `RootView` shows the dialog; Import then runs today's `Store.importing` unchanged. Drafts: a BoardKit `HeldDrafts` (new file) replaces the dictionary inside `NotesDrafts`, with `discard(ids)`. `AppModel` publishes the ids it discarded after a saved import, and `InspectorView` resets its own draft to the saved notes when its item is in that set. `Store.locked` becomes internal; the clean-up takes one hold. Decision record needed for the preview rule and the drafts rule.
- **B.** One `Library.refuseIfArchived(_:)` and one `quoted(_:)` in `Names.swift`; `Tools.swift` calls them. Blank folding goes in `introduce` only, because `BoardHistory.swift` is C's file this wave.
- **C.** `PutBackEffects` (new BoardKit file), used by a row view in `BoardHistoryView.swift`. C must keep `BoardChange.shown` (public) and `BoardChange.cut` (internal) as they are: B and A use them.

## Added from the threat model (lead, 2026-12-23)

These are must-haves. Where one differs from the text above, it wins.

- **A, stale dialog.** Inside the locked edit that imports, compare what would be replaced with what the dialog showed. If the set grew, or a replaced item changed since, import nothing, say so and show the dialog again. A test has an agent write between the preview and Import. This replaces the "accepted" stale preview above.
- **A, the dialog** also counts replaced projects, lanes, labels and modules, and items added to projects already on the board. Cancel is the default button. Names are shown as plain text (`Text(verbatim:)`).
- **A, clean-up.** Keep the one-day grace and the stop on an unreadable backup. A test runs the clean-up and `Store.edit` at the same time and both finish.
- **B.** The "Projects:/Lanes:/…" lists are capped at 20 names, then "and N more". A link title that tries to close its quote and add a command comes back as one quoted value.
- **OBD-37 was built in this wave** (item history planted by an import file): without it the import warning could be bypassed, because a file could bring records about items it did not hold. An import now takes history, links and pins only for items the file holds, and cycles and retired numbers only for projects it holds. Julian confirmed it stays (2026-12-23).
- **After review (lead):** a file time later than now is treated as newer. A file that dates its copy in the future could otherwise hide that the board's copy is newer. Fixed in f14ed9e.

## File ownership and waves

One wave, three builders, each in its own worktree, no file in two rows. Each follows the [wave 1 builder rules](2026-12-22-solid-wave-1-brief.md#rules-for-every-builder).

| | Items | Existing files | New files |
|---|---|---|---|
| A | OBD-5, 23, 28 | `BoardKit/BoardFile.swift`, `Attachments.swift`, `Store.swift`; `OpenBoard/AppModel.swift`, `NotesDrafts.swift`, `RootView.swift`, `InspectorView.swift` | `BoardKit/ImportPreview.swift`, `HeldDrafts.swift`; tests `ImportPreviewTests`, `ImportNothingWrittenTests`, `HeldDraftsTests`, `ImageCleanupLockTests` (BoardKitTests); decision `docs/50-decisions/2026-12-23-import-preview.md`; `docs/75-usertests/2026-12-23-import-confirm.md` |
| B | OBD-21, 35 | `openboard-mcp/Tools.swift`, `Names.swift`; `ServerTests.swift`, `ReleaseClaimTests.swift` (message text only) | tests `ArchivedRefusalTests`, `QuotedNamesTests`, `BlankNameTests` (AgentTests); decision `docs/50-decisions/2026-12-23-quoted-names-and-blanks.md`; `docs/75-usertests/2026-12-23-archived-and-blank-names.md` |
| C | OBD-31 | `BoardKit/BoardHistory.swift`, `OpenBoard/BoardHistoryView.swift` (not `AppModel.swift`) | `BoardKit/PutBackEffects.swift`; test `PutBackEffectsTests`; a 1,000-record sample board for the hand check; `docs/75-usertests/2026-12-23-agent-changes-1000.md` |

**Lead only, after the merges:** the indexes in `docs/75-usertests/`, `docs/50-decisions/` and `docs/60-plans/`, `docs/cybersecurity.md` and `docs/cybersecurity-controls.md` (import preview, clean-up lock, quoting), OpenBoard items, and this plan's status.

## Order and test plan

1. Threat model. 2. Builders A to C at once. 3. The lead merges one branch at a time, `swift test` after each. 4. Test engineer, security assessor, docs engineer, independent reviewer, simplifier. 5. Full check on the final commit in the wave worktree: `swift test`, `./build.sh`, doc link check, secret scan.

By hand, on sample data through `OPENBOARD_DATA`, never the real board: (1) import: over a board whose item was edited after the file's copy, Cancel then Import; on a new folder Cancel, quit, reopen; a file with a repeated id; typing in notes of the replaced item and of another one, then Import; (2) archived and blank names, through the server with the `send` helper of the wave 3 scripts; (3) the 1,000-record window.

## Open questions for Julian (each has a default the build takes)

1. **OBD-28:** drop only drafts of items in the imported file (default, keeps other typing, measure 7), or every held draft as the item says?
2. **OBD-5:** show the dialog also when only items would be dropped (default: yes)?
3. **OBD-21:** when `attach_image` is refused inside the write, remove the file it saved (default: yes)?
4. **"Newer":** judged by the last history entry, since items have no edit time. Acceptable (default: yes)?
5. **OBD-23:** the size limit stays open until you give a number.

PROPOSAL (julian): wave 5 candidates seen here and not built: names in imported history records, a dropped-images notice (unsafe ids), and a title draft dropped by an import. (Re-checking the preview when Import is pressed was built: see the stale-answer check above.)

## As built (docs engineer, 2026-12-23)

The code is merged to main (42c8ef7). Julian reported testing passed (2026-12-23); the result tables are not filled in. The rest of this section is as it stood before that. Tests were written for each acceptance criterion (see `Tests/BoardKitTests` and `Tests/AgentTests`). No hand script has been run: [import-confirm](../75-usertests/2026-12-23-import-confirm.md), [archived and blank names](../75-usertests/2026-12-23-archived-and-blank-names.md) and [agent changes at 1,000](../75-usertests/2026-12-23-agent-changes-1000.md) are all unrun. The 1,000-record timing (AC-12, AC-15) has not been judged by eye.

**Residual, not fixed:**

- Image clean-up holds the lock while it reads the backups, so a save waits meanwhile. Measured by the lead on sample data (2 MB board, 14 backups, 300 old images): the first build took 28 s in a debug build, because it searched every file once per image. It now reads each file once: 0.07 s in release, 4.5 s in debug. `OPENBOARD_MEASURE=1 swift test -c release -Xswiftc -enable-testing --filter ImageCleanupTiming`. No reviewer saw this last change.
- No test ties the import preview to everything `merge` changes. The automated review found gaps there twice.
- Asking again after the board changed rests on SwiftUI timing (steps 7 and 8 of the import hand script).
- An archived item refused at claim says "Restore it first."; the other refusals name `restore_item`.
- A deleted project's cycles stay on the board, so importing it again says it replaces a cycle nobody can see.
- A put-back count in the Agent Changes window can be stale for a moment, until the next worked-out result arrives.
- A project with a bad imported key (taken in another letter case, or not a usable key) cannot be archived by an agent, so `delete_project` is refused too.
- No size limit on an import file or on an agent's input: the number is Julian's to set.
