# Make it solid: clear the backlog in waves

2026-12-22 · Status: accepted 2026-12-22 (Julian, with the lead's picks for D3, D6 and D7). Wave 1 is merged (69883c3) and Julian has completed its hand checks. Wave 2 is built on `fix/solid-wave-2`, not merged to `main`, and none of its hand scripts has been run

## Goal

Close all 19 items in the board module "Make it solid (scan 2026-12-22)" (OBD-1 to OBD-19) in five waves, with no new feature except the Agent Changes window (OBD-29, added to wave 2). OBD-19 is split into OBD-20 to OBD-24 and closes when they close.

## Why

The [north star](../00-project/north-star.md) says this phase makes OpenBoard solid. The 19 items are the gaps from the [codebase scan](../10-research/2026-12-22-codebase-scan.md) and the measures the north star has no test for yet. When this plan was written, all 19 sat in Backlog and none was started.

## Decisions needed

Only wave 4 waits on these. Waves 1 to 3 can start without them, except where a default is named.

| No. | Question | Options | Lead's pick | Blocks |
|---|---|---|---|---|
| D1 | The size limits: an agent's input, notes, an import file, the cap on an item's history, and the number of daily backups kept (14 today). | Julian sets each number. No agent invents one. | The lead can first measure, on sample data, the sizes at which the board slows, so the numbers rest on a measurement. | OBD-8, OBD-23 |
| D2 | OBD-17: what tools tell an agent's app about themselves. | (a) Leave the hints as they are. (b) Mark the tools that rewrite or replace as destructive. | (a). The north star says smooth agents win, and being able to reverse the change carries the safety. OBD-2 and OBD-18 make that true first. | OBD-17 |
| D3 (decided: a) | OBD-3: an agent that sends no name. | (a) Record it under a clear stand-in name. (b) Refuse the change. | (a). It keeps agents smooth and the history true. **Default: if Julian has not answered when wave 1 starts, the build takes (a) and writes a decision record.** | Nothing |
| D4 | OBD-16: the secret scan's misses. The script is the standard template's, kept outside this repository. | (a) Fix the template first, then copy it here. (b) Accept the gap and keep the check by eye. | (a). Also install the Git hook in this clone with `node scripts/install-hooks.mjs`, which is Julian's step. | OBD-16 |
| D5 | README wording for OBD-12 (the build runs the tests) and OBD-24 (the line about overwriting). | The lead drafts each line. Julian approves the wording before it is committed. | As stated. | The README lines only |
| D6 (decided: a) | OBD-19 holds ten fixes in about eight files. | (a) Split it into five board items, OBD-20 to OBD-24 below. (b) Keep it as one. | (a). One item per builder, and each can be tested and closed alone. | Nothing |
| D7 (decided: a) | When the new build replaces the live `dist/OpenBoard.app`. | (a) After each wave. (b) Once, at the end. | (a). The data-loss fixes reach the real board sooner, and each step is small to reverse. The cost is four restarts of the app and the three agent apps. | Nothing |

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

1. The scope architect writes the wave's scope brief with acceptance criteria, and the security assessor adds the threat model, as the High tier asks. Wave 5 is docs and tests, so the lead writes its short brief.
2. One builder per task, in its own worktree. Builders run `swift test` and build only inside their worktree. They never run `./build.sh` in the main checkout and never touch the real board.
3. The lead merges each task branch alone into the wave branch and runs `swift test` after each.
4. The lead writes the shared files once: `docs/cybersecurity.md`, `docs/cybersecurity-controls.md`, `docs/README.md`, `docs/75-usertests/README.md` and `README.md`.
5. Checks for the tier: independent review, tests from the acceptance criteria, security review and docs audit. A simplifier pass keeps only changes that leave the tests green.
6. The board is brought up to date: lanes, notes and commit evidence on each item.
7. **Julian's steps:** approve the merge into `main`, run `./build.sh` in the main checkout (the install), and reopen the app and the three agent apps. Nothing is pushed and no pull request is opened without Julian's yes.

**Risk tier.** Waves 1 to 4 are High: they touch who an agent is, deletion, import and export, the history and the build gate. Wave 5 is docs and tests.

**Considered and not chosen.** One builder working through the items in priority order: simpler, but slow, and no faster to review. One wave per hot file: more waves with no gain.

## Files

- `Sources/BoardKit/`: `Store.swift`, `Library.swift`, `Models.swift`, `BoardFile.swift`, `Attachments.swift`, `Agents.swift`, `Markdown.swift`, `NotesDraft.swift` (new in wave 1), `BoardHistory.swift` (new in wave 2)
- `Sources/openboard-mcp/`: `Tools.swift`, `Server.swift`, `Names.swift`
- `Sources/OpenBoard/`: `RootView.swift`, `AppModel.swift`, `InspectorView.swift`, `ItemSheets.swift`, `AttachmentViews.swift`, `ProjectSheets.swift`, `OpenBoardApp.swift`, `BoardView.swift`, and `DeleteConfirmation.swift` and `NotesDrafts.swift` (both new in wave 1), `BoardHistoryView.swift` (new in wave 2)
- `Tests/`: new files only, apart from `MarkdownTests.swift`, `ServerTests.swift` (edited by the wave 1 review fixes), `ActingTests.swift` and the format number in `AttachmentTests.swift` (both edited in wave 2), and the one test in `AttachmentTests.swift` that cannot fail today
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
| OBD-2 | Project, lane, label and module changes in the history, and Put back. Builder A | 2 | `Library.swift`, `BoardHistory.swift`, `BoardFile.swift`, `Agents.swift`, `ActingTests.swift`, the format number in `AttachmentTests.swift`, new test files, the two security docs, a decision record, a user test script | OBD-6, OBD-13, OBD-4 | built, not merged to `main` | e9e1886 |
| OBD-10 | Say so when an export leaves out an image. Builder B | 2 | `Attachments.swift`, `AppModel.swift`, new test file, a user test script | | built, not merged to `main` | c481658 |
| OBD-15 (write) | Write the two hand-check scripts. Builder C | 2 | two files in `docs/75-usertests/` | | built, not merged to `main` | aa46523 |
| OBD-29 | The Agent Changes window. Builder D | 2 | `BoardHistoryView.swift`, `OpenBoardApp.swift`, a decision record, a user test script | OBD-2 | built, not merged to `main` | b56ea85 |
| OBD-5 | Warn before an import replaces newer work | 3 | `BoardFile.swift`, `AppModel.swift`, new test file | OBD-2, OBD-10 | accepted | |
| OBD-9 | Refuse or clamp out-of-range times | 3 | `Models.swift` and `BoardHistory.swift`: the fix is where the file is read, not at the crash line in `Library.swift`. New test file | OBD-2 | accepted | |
| OBD-14 | The missing data-safety tests | 3 | new test files, `AttachmentTests.swift`, `Store.swift` only if a test needs a seam | OBD-1, OBD-2 | accepted | |
| OBD-18 | Show an agent's link edit can be put back | 3 | new test file | OBD-2 | accepted | |
| OBD-20 | `Library.update` and `add` check link schemes and image ids; the comment says format 16 | 3 | `Library.swift`, new test file | OBD-2 | accepted | |
| OBD-21 | Archived items refuse `edit_link`, `rename_image` and `attach_image`; refusals quote board names | 3 | `Tools.swift`, `Names.swift`, new test file | OBD-2 | accepted | |
| OBD-22 | Settings sheets do not save an old copy; notes typed just before quitting are saved | 3 | `ProjectSheets.swift`, `InspectorView.swift`, `OpenBoardApp.swift` | OBD-4, OBD-11 | accepted | |
| OBD-8 | Limit agent input and cap the history, `board_history` too | 4 | `Tools.swift`, `Library.swift`, new test file | D1, OBD-20, OBD-21 | accepted | |
| OBD-23 | Import size limit and a notice for dropped items; image clean-up under the lock | 4 | `BoardFile.swift`, `Attachments.swift`, `Store.swift`, new test file | D1, OBD-5 | accepted | |
| OBD-24 | The version number in one place; the README line about overwriting | 4 | `Resources/Info.plist`, `build.sh`, `Server.swift`, `README.md` | D5 | accepted | |
| OBD-17 | How tools describe themselves | 4 | a decision record; `Tools.swift` only if D2 is (b), done by the OBD-8 builder | D2, OBD-8 | accepted | |
| OBD-16 | The secret scan's misses | 4 | `scripts/check-secrets.mjs`, `scripts/install-hooks.mjs` | D4 | accepted | |
| OBD-15 (run) | Julian runs both hand-check scripts on the final build | 5 | result tables in the two scripts | all | accepted | |

Wave 5 also holds the last full check on the final commit and the last install.

Wave 1 is merged (69883c3). Julian has completed its hand checks (reported 2026-12-22); the scripts' result tables are not filled in. Its commit column shows each builder branch's last commit. The review follow-ups 193ff99 and 20676d2 came after. Files and departures are in the [wave 1 scope brief](2026-12-22-solid-wave-1-brief.md#as-built). The installed app has not been rebuilt since, so wave 1 is not yet in daily use.

Wave 2 is built on `fix/solid-wave-2` and not merged to `main`. None of its hand scripts has been run. Its commit column shows each builder branch's last commit; the test additions 64d283f and cdd066c came after. File owners are in the [wave 2 scope brief](2026-12-22-solid-wave-2-brief.md#file-ownership). Unlike step 4 above, builder A wrote the two security docs.

Follow-ups outside wave 1: OBD-25 (a missing library file with backups present is read as an empty board), OBD-26, OBD-27 and OBD-28.

## Open questions

- **A rule with no test and no item.** The scan lists "agents cannot remove a link or an image" as a rule with no test. No backlog item covers it. `PROPOSAL:` to julian: add one test for it to OBD-14.
- **Low gaps that OBD-19 does not list.** Backups sit on the same disk and are pruned by file name. There is no hardened runtime and no lint. The archive rule puts back ids only, which OBD-2 closes in part. Accessibility is out of scope in the north star. `PROPOSAL:` to julian: say which of these become items, if any.
- **OBD-1's trigger** is not confirmed. The wave 1 builder first writes the test that reproduces it.
- **Builders.** The standard builder role is for server code in another language. Swift tasks go to a general agent with the same brief and rules.
