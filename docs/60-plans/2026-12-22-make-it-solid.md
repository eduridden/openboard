# Make it solid: clear the backlog in waves

2026-12-22 · Status: accepted 2026-12-22 (Julian, with the lead's picks for D3, D6 and D7). Wave 1 is merged (69883c3) and Julian has completed its hand checks. Wave 2 is merged (ee9547d), and none of its hand scripts has been run. Wave 3 is merged (d75c3e1)

## Goal

Close all 19 items in the board module "Make it solid (scan 2026-12-22)" (OBD-1 to OBD-19) in six waves, with no new feature except the Agent Changes window (OBD-29, added to wave 2). OBD-19 is split into OBD-20 to OBD-24 and closes when they close.

On 2026-12-23 Julian asked that the next wave fix all the bugs in the backlog. Wave 3 is now that [bug wave](2026-12-23-solid-wave-3-brief.md) (OBD-9, 22, 25, 26, 27, 30, 32), and the later waves each moved back by one.

## Why

The [north star](../00-project/north-star.md) says this phase makes OpenBoard solid. The 19 items are the gaps from the [codebase scan](../10-research/2026-12-22-codebase-scan.md) and the measures the north star has no test for yet. When this plan was written, all 19 sat in Backlog and none was started.

## Decisions needed

Only wave 5 waits on these. Waves 1 to 4 can start without them, except where a default is named.

| No. | Question | Options | Lead's pick | Blocks |
|---|---|---|---|---|
| D1 | The size limits: an agent's input, notes, an import file, the cap on an item's history, and the number of daily backups kept (14 today). | Julian sets each number. No agent invents one. | The lead can first measure, on sample data, the sizes at which the board slows, so the numbers rest on a measurement. | OBD-8, OBD-23, OBD-27 (name length) |
| D2 | OBD-17: what tools tell an agent's app about themselves. | (a) Leave the hints as they are. (b) Mark the tools that rewrite or replace as destructive. | (a). The north star says smooth agents win, and being able to reverse the change carries the safety. OBD-2 and OBD-18 make that true first. | OBD-17 |
| D3 (decided: a) | OBD-3: an agent that sends no name. | (a) Record it under a clear stand-in name. (b) Refuse the change. | (a). It keeps agents smooth and the history true. **Default: if Julian has not answered when wave 1 starts, the build takes (a) and writes a decision record.** | Nothing |
| D4 | OBD-16: the secret scan's misses. The script is the standard template's, kept outside this repository. | (a) Fix the template first, then copy it here. (b) Accept the gap and keep the check by eye. | (a). Also install the Git hook in this clone with `node scripts/install-hooks.mjs`, which is Julian's step. | OBD-16 |
| D5 | README wording for OBD-12 (the build runs the tests) and OBD-24 (the line about overwriting). | The lead drafts each line. Julian approves the wording before it is committed. | As stated. | The README lines only |
| D6 (decided: a) | OBD-19 holds ten fixes in about eight files. | (a) Split it into five board items, OBD-20 to OBD-24 below. (b) Keep it as one. | (a). One item per builder, and each can be tested and closed alone. | Nothing |
| D7 (decided: a) | When the new build replaces the live `dist/OpenBoard.app`. | (a) After each wave. (b) Once, at the end. | (a). The data-loss fixes reach the real board sooner, and each step is small to reverse. The cost is five restarts of the app and the three agent apps. | Nothing |

Julian's answers for wave 2 (2026-12-22, as relayed by the lead):

- The records of agents' changes are shown in the app.
- Each record has a **Put back** button.
- The [north star](../00-project/north-star.md), under Out of scope, now reads: "New features in this phase, except the Agent Changes window, which lets the user see and reverse agent changes (Julian, 2026-12-22)."
- An agent creating, archiving or restoring a project is recorded.

## Approach

**Waves are built from file collisions, not from priority.** Tasks in one wave share no file, so each builder works alone in its own worktree and branch. Five files are touched by many items (`Library.swift`, `Tools.swift`, `BoardFile.swift`, `Models.swift`, `AppModel.swift`), so each has one owner per wave. Every task puts its tests in a new test file.

**The guards go first.** Wave 1 makes `./build.sh` run the tests (OBD-12) and adds the test that fails when a tool skips `Library.acting(as:)` (OBD-13). Later waves run under both.

**OBD-6 goes before OBD-2.** A history entry today must name an item (`Change.itemID`). A lane, label or module change has no item, so OBD-2 needed a new file format number: the library is now format 16, with a new list, `board_history` ([decision](../50-decisions/2026-12-22-board-history.md)). Exports stay format 14. An older app or server refuses the file, and OBD-6 makes a wave 1 app give the right advice. The install after wave 2 needs the app and all three agent apps quit and reopened.

**Each wave runs the same way.**

1. The scope architect writes the wave's scope brief with acceptance criteria, and the security assessor adds the threat model, as the High tier asks. Wave 6 is docs and tests, so the lead writes its short brief.
2. One builder per task, in its own worktree. Builders run `swift test` and build only inside their worktree. They never run `./build.sh` in the main checkout and never touch the real board.
3. The lead merges each task branch alone into the wave branch and runs `swift test` after each.
4. The lead writes the shared files once: `docs/cybersecurity.md`, `docs/cybersecurity-controls.md`, `docs/README.md`, `docs/75-usertests/README.md` and `README.md`.
5. Checks for the tier: independent review, tests from the acceptance criteria, security review and docs audit. A simplifier pass keeps only changes that leave the tests green.
6. The board is brought up to date: lanes, notes and commit evidence on each item.
7. **Julian's steps:** approve the merge into `main`, run `./build.sh` in the main checkout (the install), and reopen the app and the three agent apps. Nothing is pushed and no pull request is opened without Julian's yes.

**Risk tier.** Waves 1 to 5 are High: they touch who an agent is, deletion, import and export, the history and the build gate. Wave 6 is docs and tests.

**Considered and not chosen.** One builder working through the items in priority order: simpler, but slow, and no faster to review. One wave per hot file: more waves with no gain.

## Files

- `Sources/BoardKit/`: `Store.swift`, `Library.swift`, `Models.swift`, `BoardFile.swift`, `Attachments.swift`, `Agents.swift`, `Markdown.swift`, `NotesDraft.swift` (new in wave 1), `BoardHistory.swift` (new in wave 2), `ProjectEdit.swift` (new in wave 3)
- `Sources/openboard-mcp/`: `Tools.swift`, `Server.swift`, `Names.swift`
- `Sources/OpenBoard/`: `RootView.swift`, `AppModel.swift`, `InspectorView.swift`, `ItemSheets.swift`, `AttachmentViews.swift`, `ProjectSheets.swift`, `OpenBoardApp.swift`, `BoardView.swift`, and `DeleteConfirmation.swift` and `NotesDrafts.swift` (both new in wave 1), `BoardHistoryView.swift` (new in wave 2)
- `Tests/`: new files only, apart from `MarkdownTests.swift`, `ServerTests.swift` (edited by the wave 1 review fixes), `ActingTests.swift` and the format number in `AttachmentTests.swift` (both edited in wave 2), `BoardHistoryTests.swift` (edited in wave 3), `PutBackTests.swift` (edited by the wave 3 review fixes), and the one test in `AttachmentTests.swift` that cannot fail today
- `build.sh`, `Resources/Info.plist`, `README.md`, `docs/`

## Done means

- All 19 items are in the Deployed lane with test and commit evidence, or are closed by a decision record that Julian agreed.
- `swift test` passes, and `./build.sh` runs it first and makes no app when a test fails.
- Each north star measure from 1 to 8 and 10 has the tests it names. Measure 8 has its numbers from Julian.
- Julian has run both hand-check scripts on sample data and filled in the result tables (measure 11).
- `docs/cybersecurity.md` shows weaknesses W6 to W12 as closed or accepted, each with its commit or decision.
- `node scripts/check-doc-links.mjs` reports 0 broken, and the secret scan passes on every commit.

## Tasks

| id | task | wave | files | deps | status | commit |
|---|---|---|---|---|---|---|
| OBD-12 | Run the tests inside `build.sh` | 1 | `build.sh`, `docs/00-project/conventions.md` | D5 for the README line | merged 69883c3 | 9c84243 |
| OBD-13 | Test that fails when a tool skips `Library.acting(as:)` | 1 | `Tools.swift` (the seam), `ActingTests.swift`. Same builder as OBD-3 |  | merged 69883c3 | 8ffeae1 |
| OBD-1 | A file-read error is not an empty board | 1 | `Store.swift`, `StoreReadErrorTests.swift` |  | merged 69883c3 | 2d2e564 |
| OBD-3 | An agent with no name | 1 | `Server.swift`, `Tools.swift`, `AgentNameTests.swift`, a decision record. Same builder as OBD-13 | D3 (has a default) | merged 69883c3 | 8ffeae1 |
| OBD-6 | Right advice for a newer file | 1 | `RootView.swift`, `BoardFile.swift`, `AppModel.swift`, `Library.swift`, `LoadFailureTests.swift`, a user test script, a decision record |  | merged 69883c3 | 19fba7b |
| OBD-7 | Slow Markdown heading pattern | 1 | `Markdown.swift`, `MarkdownTests.swift` |  | merged 69883c3 | 99938a0 |
| OBD-11 | Ask before every permanent delete | 1 | `ItemSheets.swift`, `AttachmentViews.swift`, `ProjectSheets.swift`, `BoardView.swift`, `DeleteConfirmation.swift`, `AppModel.swift` (9c67ac0), a user test script |  | merged 69883c3 | 96a924f |
| OBD-4 | Keep typed notes when a save fails | 1 | `InspectorView.swift`, `NotesDraft.swift`, `NotesDrafts.swift`, `NotesDraftTests.swift`, a user test script |  | merged 69883c3 | d039319 |
| OBD-2 | Project, lane, label and module changes in the history, and Put back. Builder A | 2 | `Library.swift`, `BoardHistory.swift`, `BoardFile.swift`, `Agents.swift`, `ActingTests.swift`, the format number in `AttachmentTests.swift`, new test files, the two security docs, a decision record, a user test script | OBD-6, OBD-13, OBD-4 | merged ee9547d | e9e1886 |
| OBD-10 | Say so when an export leaves out an image. Builder B | 2 | `Attachments.swift`, `AppModel.swift`, new test file, a user test script | | merged ee9547d | c481658 |
| OBD-15 (write) | Write the two hand-check scripts. Builder C | 2 | two files in `docs/75-usertests/` | | merged ee9547d | aa46523 |
| OBD-29 | The Agent Changes window. Builder D | 2 | `BoardHistoryView.swift`, `OpenBoardApp.swift`, a decision record, a user test script | OBD-2 | merged ee9547d | b56ea85 |
| OBD-9 | Clamp out-of-range times where a file is read. Builder A | 3 | `BoardFile.swift`, new test file, `BoardHistoryTests.swift` | OBD-2 | merged d75c3e1 | bea4c21 |
| OBD-25 | A missing board file with backups or images is not an empty board. Builder A | 3 | `Store.swift`, `BoardFile.swift`, `Library.swift`, `Server.swift`, `AppModel.swift`, new test files, a decision record, a user test script | OBD-1 | merged d75c3e1 | bea4c21 |
| OBD-26 | Releasing another agent's claim needs `force`. Builder B | 3 | `Tools.swift`, `Agents.swift`, new test file, a decision record, a user test script | | merged d75c3e1 | 8329b5d |
| OBD-27, OBD-32 | An agent name cannot look like the user. Julian set the length cap at 64 characters (2026-12-23). Builder B | 3 | `BoardHistory.swift`, new test file | OBD-3 | merged d75c3e1; the length cap merged 81690f4 | 8329b5d, 8d7e915 |
| OBD-33 | The Lanes, Labels and Modules tabs, and the lane header, write only what changed | 3 | `ProjectSheets.swift`, `ProjectEdit.swift`, `BoardView.swift`, new test file, a user test script | OBD-22 | merged 81690f4 | 39ff639 |
| OBD-30 | Menu commands act only from the main window. Builder C | 3 | `OpenBoardApp.swift`, `BoardHistoryView.swift`, `RootView.swift`, a user test script | OBD-29 | merged d75c3e1 | c44aada |
| OBD-22 | Settings sheets do not save an old copy; notes typed just before quitting are saved. Builder D | 3 | `ProjectSheets.swift`, `InspectorView.swift`, `ProjectEdit.swift` (new), new test file, a user test script | OBD-4, OBD-11 | merged d75c3e1 | 08c6cff |
| OBD-5 | Warn before an import replaces newer work | 4 | `BoardFile.swift`, `AppModel.swift`, `RootView.swift`, `ImportPreview.swift` (new), new test files, a decision record, a user test script | OBD-2, OBD-10 | built, on `fix/solid-wave-4`; not merged to main | 841f69c |
| OBD-14 | The missing data-safety tests | 4 | new test files, `AttachmentTests.swift`, `Store.swift` only if a test needs a seam | OBD-1, OBD-2 | accepted | |
| OBD-18 | Show an agent's link edit can be put back | 4 | new test file | OBD-2 | accepted | |
| OBD-20 | `Library.update` and `add` check link schemes and image ids; the comment says format 16 | 4 | `Library.swift`, new test file | OBD-2 | accepted | |
| OBD-21 | Archived items refuse `edit_link`, `rename_image` and `attach_image`; refusals quote board names | 4 | `Tools.swift`, `Names.swift`, new test files, a decision record, a user test script | OBD-2 | built, on `fix/solid-wave-4`; not merged to main | 08a48b6 |
| OBD-28 | An import drops the typing held for the items it brings in | 4 | `HeldDrafts.swift` (new), `NotesDrafts.swift`, `InspectorView.swift`, `AppModel.swift` | OBD-5 | built, on `fix/solid-wave-4`; not merged to main | d5e1b0f |
| OBD-31 | The Agent Changes window works out put-back counts once, off the main actor | 4 | `PutBackEffects.swift` (new), `BoardHistoryView.swift`, new test file, a user test script | OBD-29 | built, on `fix/solid-wave-4`; not merged to main. Not yet timed by hand | 26ed644 |
| OBD-35 | Names that draw blank count as a space | 4 | `Tools.swift`, `Names.swift`, new test file | OBD-21 | built, on `fix/solid-wave-4`; not merged to main | fdfde5b |
| OBD-37 | An import takes records only about what the file holds, and always asks before changing the board. Built in wave 4 because without it the import warning could be bypassed. Julian confirmed it stays (2026-12-23) | 4 | `BoardFile.swift`, `ImportPreview.swift` | OBD-5 | built, on `fix/solid-wave-4`; not merged to main | b14ac9f |
| OBD-8 | Limit agent input and cap the history, `board_history` too | 5 | `Tools.swift`, `Library.swift`, new test file | D1, OBD-20, OBD-21 | accepted | |
| OBD-23 | Import size limit and a notice for dropped items; image clean-up under the lock | 5 | `BoardFile.swift`, `Attachments.swift`, `Store.swift`, new test file | D1, OBD-5 | partly built in wave 4 (the dropped-items notice and the clean-up under the lock, on `fix/solid-wave-4`, not merged to main); the size limit waits for Julian's number | 3622419 |
| OBD-24 | The version number in one place; the README line about overwriting | 5 | `Resources/Info.plist`, `build.sh`, `Server.swift`, `README.md` | D5 | accepted | |
| OBD-17 | How tools describe themselves | 5 | a decision record; `Tools.swift` only if D2 is (b), done by the OBD-8 builder | D2, OBD-8 | accepted | |
| OBD-16 | The secret scan's misses | 5 | `scripts/check-secrets.mjs`, `scripts/install-hooks.mjs` | D4 | accepted | |
| OBD-15 (run) | Julian runs both hand-check scripts on the final build | 6 | result tables in the two scripts | all | accepted | |

Wave 6 also holds the last full check on the final commit and the last install.

Wave 1 is merged (69883c3). Julian has completed its hand checks (reported 2026-12-22); the scripts' result tables are not filled in. Its commit column shows each builder branch's last commit. The review follow-ups 193ff99 and 20676d2 came after. Files and departures are in the [wave 1 scope brief](2026-12-22-solid-wave-1-brief.md#as-built). The app was rebuilt from main (d0d67a8) on 2026-12-23.

Wave 2 is merged (ee9547d). Julian reported testing passed (2026-12-23); the result tables are not filled in. Its commit column shows each builder branch's last commit; the test additions 64d283f and cdd066c came after. File owners are in the [wave 2 scope brief](2026-12-22-solid-wave-2-brief.md#file-ownership). Unlike step 4 above, builder A wrote the two security docs.

Wave 3 is merged (d75c3e1). Julian merged it without its hand checks (2026-12-23). Its commit column shows each builder branch's last commit, and for builder A the follow-ups a89fb23 and bea4c21 on top of 68bf616. One departure from the brief's test plan: an existing test in `BoardHistoryTests.swift` now expects clamped times. These came after: more tests (a54b05e, e081e81); the review fixes (890e364), which also added a test to `PutBackTests.swift`; the hand-script updates (ce7bcef); and d7cc06d with bd7721d, after which board commands do nothing while the screen says the data can't be read. A sheet already open stays open, so what was typed in it is kept. `swift test` passed on bd7721d (208 and 67 tests). None of its four hand scripts has been run. File owners are in the [wave 3 brief](2026-12-23-solid-wave-3-brief.md#design-and-file-ownership).

Later follow-ups outside the module: the bugs OBD-25, 26, 27, 30 and 32 are in wave 3. OBD-28, 31, 35 and 37 are in wave 4, with OBD-5, 21 and part of 23.

## Open questions

- **A rule with no test and no item.** The scan lists "agents cannot remove a link or an image" as a rule with no test. No backlog item covers it. `PROPOSAL:` to julian: add one test for it to OBD-14.
- **Low gaps that OBD-19 does not list.** Backups sit on the same disk and are pruned by file name. There is no hardened runtime and no lint. The archive rule puts back ids only, which OBD-2 closes in part. Accessibility is out of scope in the north star. `PROPOSAL:` to julian: say which of these become items, if any.
- **OBD-1's trigger** is not confirmed. The wave 1 builder first writes the test that reproduces it.
- **Builders.** The standard builder role is for server code in another language. Swift tasks go to a general agent with the same brief and rules.
