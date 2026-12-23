# Make it solid, wave 3: the backlog bugs

2026-12-23 · Status: approved by Julian (2026-12-23); merged (d75c3e1). Julian merged it without the hand checks of AC-8, 10, 19 and 21 (2026-12-23) (scope brief for wave 3 of the [accepted plan](2026-12-22-make-it-solid.md))

## Outcome and why

Fix every backlog item of type bug: OBD-9, 22, 25, 26, 27, 30 and 32. Julian, 2026-12-23: "I want our next wave to focus on fixing all the bugs in the backlog." They serve the north star's data safety, user control and true record of who did what.

**Non-goals:** the other old wave 3 tasks (now wave 4); a name length cap or any other size limit (D1); new screens; owner checks on tools other than `release_item`.

**Tier: High** (import, deletion keys, who an agent is, the save path). Data stays on the Mac; no roles, tenants, sign-in, network or AI calls. Before the build, the security assessor adds the threat model.

## Confirmed by reading the code (nothing was run)

| Item | Finding |
|---|---|
| OBD-9 | Confirmed. Times are read unbounded (`Sources/BoardKit/Models.swift:278`), and `now() - history[last].at` overflows at `Sources/BoardKit/Library.swift:451` on your next title or notes edit of that item. `repair` (`Sources/BoardKit/BoardFile.swift:180`) clamps numbers, not times. Date formatting of extreme values is not checked |
| OBD-22, sheet | Confirmed. `Sources/OpenBoard/ProjectSheets.swift:151` saves the copy taken when the sheet opened, so closing it undoes an agent's `archive_project` |
| OBD-22, quit | Not confirmed. There is no quit hook (`Sources/OpenBoard/OpenBoardApp.swift:33`), and notes save after a second or when the view goes (`Sources/OpenBoard/InspectorView.swift:154`). Whether a quit runs that is for the hand test |
| OBD-25 | Confirmed. With no file, `load` returns an empty board (`Sources/BoardKit/Store.swift:54`), and the next save writes it |
| OBD-26 | Confirmed. `release_item` calls `release` with no check (`Sources/openboard-mcp/Tools.swift:353`); `claim_item` checks at line 333 |
| OBD-27, 32 | Confirmed. Only the exact text "the user" is refused (`Sources/BoardKit/BoardHistory.swift:546`), and there is no length cap |
| OBD-30 | Confirmed. The menu guard only excludes Agent Changes (`Sources/OpenBoard/OpenBoardApp.swift:50`) |

## Acceptance criteria

`swift test` unless marked (hand).

- **AC-1** (OBD-9) Loading or importing a file with the smallest and largest times (project, item, history, board record, link, image) brings each into 0 to 253402000000000 (year 9999, the bound at `BoardHistoryView.swift:121`). A title and notes edit then works, and `get_item` with history answers.
- **AC-2** (OBD-25) No `Library.json`, with a `.json` in `Backups` or a file in `Images`: load and save both fail, nothing is written, and no image is removed. Also when the file vanishes while a copy is loaded. The server answers with the refusal and "Tell the user".
- **AC-3** (OBD-25) The message says the board file is missing, how to put a backup back, and how to start afresh by moving `Backups` and `Images` away.
- **AC-4** (OBD-25) A new folder, or one with only an empty `Backups`, is still an empty board. **An import with images onto it works.** Today `read(export:)` writes images before the save (`Sources/OpenBoard/AppModel.swift:237`), so the app calls it inside the `Store.edit` closure, after the load has passed. The file is still written one way only.
- **AC-5** (OBD-26) `release_item` uses the same rule as `claim_item`: a claim this process did not make is refused, under its own name too, and nothing changes, `lane` included. With the new argument `force` it works. A claim this process made, also under an earlier name, releases without it. An unclaimed item behaves as today.
- **AC-6** (OBD-32) A name whose letters and digits alone read "theuser", in any case, is recorded as `unnamed agent`: braille blank, full stop, hyphen or no space.
- **AC-7** (OBD-27) The same for "user" and "you", and after folding width, style, accents and a listed set of Cyrillic and Greek look-alikes. Names in `WaveTwoReviewTests` that are kept today stay kept. A decision record gives the list and says it cannot be complete.
- **AC-8** (OBD-30, hand) With Settings in front, no Item or Project menu command or key changes the board, with "Ask before deleting" on or off. They still work from the main window and its sheets, and `⌘⌫` in a text field still deletes text.
- **AC-9** (OBD-22) Saving Project Settings writes only the fields you changed, so an agent's archive made meanwhile stays.
- **AC-10** (OBD-22, hand) Notes and a title typed in the open inspector, and a project name not yet submitted, are saved on quit by `⌘Q` and by closing the main window.
- **AC-11** Each hand check has a script in `docs/75-usertests/`, on sample data.

### From the threat model (2026-12-23)

- **AC-12** (A) If `Backups` or `Images` exists but cannot be listed, `load` throws; it never answers with an empty board.
- **AC-13** (A) A loaded board whose file vanishes is refused on `load` and `edit`, even with no backup or image yet. "Was loaded" is tracked apart from the file version, which can be nil after a save.
- **AC-14** (A) In the missing state every tool refuses, reads too, writes nothing and says "Tell the user. Don't create, move or restore any file yourself." The message shows `~`, never the home path.
- **AC-15** (A) `.DS_Store`, `Library.lock` and an empty `Backups` still load as a new, empty board.
- **AC-16** (A) An import that will not save writes no image and no board file, keeps the "couldn't be read" message, refuses a non-UUID image id and overwrites no existing image.
- **AC-17** (B) The release check runs inside the write, before the release and any lane move; a refusal leaves the file and the process's claim list unchanged; a forced release records both names.
- **AC-18** (B) After process A's claim is released and process B claims under the same name, A cannot release or re-claim it without `force`. A forced takeover under the same name is recorded. B also owns `BoardKit/Agents.swift` for this.
- **AC-19** (C) Menu commands run only when the key window is positively the main window, its sheet or popover. An unknown or nil key window does nothing. The guard is in the action.
- **AC-20** (D) Only what you changed is written, applied to the newest item or project inside `Store.edit`; never `archived`, `sortOrder` or `createdAt`. With nothing typed, quitting leaves an agent's rename or notes as they are.
- **AC-21** (D, hand) Quit with Project Settings open and a name not submitted, and after closing the main window with Settings or Agent Changes open.
- **AC-22** (A) AC-1 holds for `Library(data:)` and `merge`, `completedAt` inside board records included.
- **AC-23** (B) Name folding ignores the current locale, handles a 1 MB name quickly, never stores an empty name and changes only the comparison, not a kept name.

**Accepted risks, not fixed here:** `force` and client names are self-declared, so these checks stop accidents, not a hostile agent; names in imported history are not re-checked; names have no length cap (D1).

## Design and file ownership

No file is in two rows, so all four run in one step. Each writes its failing test first, in a new test file, and follows the [wave 1 builder rules](2026-12-22-solid-wave-1-brief.md#rules-for-every-builder).

| Builder | Items | Existing files | New files |
|---|---|---|---|
| A | OBD-9, 25 | `BoardKit/BoardFile.swift`, `Store.swift`, `Library.swift` (a `BoardError` kind only), `openboard-mcp/Server.swift`, `OpenBoard/AppModel.swift` | tests, `docs/50-decisions/2026-12-23-missing-board-file.md`, `docs/75-usertests/2026-12-23-missing-board-file.md` |
| B | OBD-26, 27, 32 | `openboard-mcp/Tools.swift`, `BoardKit/BoardHistory.swift` (`recordedName` only), `BoardKit/Agents.swift` (AC-18) | tests, `docs/50-decisions/2026-12-23-agent-names-and-release.md`, `docs/75-usertests/2026-12-23-names-and-release.md` |
| C | OBD-30 | `OpenBoard/OpenBoardApp.swift`, `BoardHistoryView.swift`, `RootView.swift` | `docs/75-usertests/2026-12-23-menu-keys.md` |
| D | OBD-22 | `OpenBoard/ProjectSheets.swift`, `InspectorView.swift` | `BoardKit/ProjectEdit.swift`, tests, `docs/75-usertests/2026-12-23-settings-and-quit.md` |

Paths without a folder are beside the one before them, under `Sources/`.

- **A.** Clamp times in `repair`, so both load and import get it. A new error kind gives the missing file its own advice; the server's "Tell the user" line covers it too. The missing-file check sits in `load` only, not in `save(image:)` or `export`: tests in `AttachmentTests` and `ExportImageTests` save images in a folder with no board and must stay green. `attach_image` already reads the board before it saves a file (`Tools.swift:294`).
- **B.** One comparison in `recordedName` covers claims, records and the tools.
- **C.** Ask "is the key window the main one, or its sheet or popover?" instead of "is it not Agent Changes?".
- **D.** The quit save is a `willTerminate` receiver inside the two views, so `OpenBoardApp.swift` stays with C (the plan expected D to edit it). Restore in `SettingsView.swift:41` was checked and is left: it redraws from the newest board, and agents can change only `archived`, which it sets.

**Lead only, after the merge:** `docs/cybersecurity.md` (the missing-file line, W7, W11; OBD-9's item asks for the same commit, this puts it in the same merge), `docs/cybersecurity-controls.md`, the indexes in `docs/`, `docs/50-decisions/` and `docs/75-usertests/`, and the plan.

## Order

1. Threat model. Its must-haves join this brief.
2. Builders A to D at once, each in its own worktree.
3. The lead merges one branch at a time, running `swift test` after each, then writes the shared files.
4. Test engineer, security assessor, docs engineer, independent reviewer, simplifier.
5. Full check on the final commit: `swift test`, `./build.sh` in the wave worktree (never the main checkout), the doc link check, the secret scan and the check by eye. Then Julian's merge and install.

## Test plan

- **Tests:** AC-1 to 7 and 9, on temporary folders. No existing test is weakened; `AgentNameTests`, `WaveTwoReviewTests` and `ServerTests` should pass unedited.
- **By hand**, on a folder set with `OPENBOARD_DATA`: (1) missing file: move `Library.json` away, open, read the message, put a backup back, then import onto a new folder; (2) menu keys: select a card, open Settings, press `⌘Return`, `⌘]`, `⌘⌃A`, `⌘⌫`, with asking on and off; (3) settings and quit: archive the project through the server with Project Settings open, press Done; type notes and quit within a second, both ways, and reopen; (4) names and release: through the server, try a look-alike name, and release another process's claim without and with `force`.

## Risks

- A tighter name rule also renames board records when read (`BoardHistory.swift:105`). Item history entries are left as they are.
- A name that only resembles "user" or "you" in the listed ways is now refused.
- The missing-file check cannot see a board lost before its first backup if it has no images.
- `update_item` to Done and a `set_lanes` change to Done can still end another agent's claim. OBD-26 covers `release_item` only.
- After an agent's app restarts, releasing its own earlier claim needs `force`, as claiming it again does.
- An import that fails to save removes the images it wrote. If the app dies during an import onto a new board, that board is refused until `Images` is moved.
- A save that fails during quit is lost without a message. Drafts held for other items are not retried (OBD-28).
- Clamped times replace the file's values at the next save; the daily backup keeps the old ones.
- OBD-27 closes only in part until the length cap has a number.

## Questions for Julian (each has a default the build takes)

1. **OBD-9:** clamp out-of-range times, or refuse the file? Default: clamp, as numbers are today; refusing would also lock a board that already holds one.
2. **OBD-26:** may an agent release a claim under its own name from an earlier conversation without `force`? Default: no, one rule with `claim_item`. A yes makes agents stop less, but release then claim would get round `claim_item`.
3. **OBD-27:** also refuse "user" and "you", and use a short look-alike list? Default: yes.
4. **OBD-27:** what length cap for a name? No default: none is added, and the item stays open for it with D1.
5. **OBD-25:** does a file in `Images` alone count, with no backup? Default: yes, as the item asks.
