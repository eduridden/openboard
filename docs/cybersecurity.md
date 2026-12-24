# OpenBoard — cybersecurity overview

*For Julian's own use: OpenBoard is a personal tool and needs no outside review (Julian, 2026-12-22). Status: short form, filled from the code on 2026-12-22, and updated for wave 1 as built (merged 69883c3; Julian completed its hand checks) for the board history of wave 2, and for the wave 3 bug fixes as built (merged d75c3e1; Julian merged without running its hand scripts, 2026-12-23).*

**Kept current:** every change to a security boundary (the MCP tools, what agents may do, the data file and its lock, links, images, import and export, secrets) updates this file and [cybersecurity-controls.md](cybersecurity-controls.md) in the same commit.

## 1. Summary for sign-off

OpenBoard is a personal tool with one user on one Mac. It has no sign-in, no server and no network calls of its own. Only Julian signs off a change. The [north star](00-project/north-star.md) holds the lines that never move.

## 2. The system at a glance

- **The app** (`Sources/OpenBoard`) is a native macOS app. It reads and writes one library file on the Mac.
- **The MCP server** (`Sources/openboard-mcp`) is a small program that an AI agent's app starts on the same Mac. It talks to that app over stdin and stdout only. It opens no network port.
- **Actions in Spotlight and Shortcuts** (`Sources/OpenBoard/Intents`, `Sources/BoardKit/BoardActions.swift`): a second write path beside the app and the server. They add, move, archive and list, through `Store.edit` and `Library.acting(as:)`. A normal build puts them in the app; `--no-actions` leaves them out ([component doc](30-components/app-intents.md)).
- **The data rules** (`Sources/BoardKit`) are shared by both. The code has no outside dependencies.
- **The data** is one `Library.json`, daily copies in `Backups`, and image files in `Images`, all in the user's Application Support folder. The app also reads the user's own SVG icons from `Icons` there; a `custom:` icon name, which can arrive in an imported file, is only compared with the names in that folder.

## 3. Strengths

### 3.1 Identity and sessions

There is no sign-in. The app and the server run as the Mac user and rely on the Mac account for access. Each agent's changes to an item are recorded in its history under the name the agent's app sends, or `unnamed agent`. An empty, blank or zero-width name, one with no letter or digit, and one that reads as the person are not used: the agent's earlier usable name stays, or `unnamed agent` if there has been none (`Tools.introduce` in `Sources/openboard-mcp/Tools.swift`). A longer name than 64 Unicode scalars is cut to 64, not refused. `Library.acting(as:)`, `Library.claim`, the name of a record read from a file and the Agent Changes window apply the same rule (`Library.recordedName`). Claims, item history entries and the items inside a record are read from a file as written. The name is not verified.

A name reads as the person when its letters and digits alone spell `theuser`, `user` or `you`, after width, style, accents, case and a listed set of Cyrillic and Greek look-alikes are set aside. A long name is judged both whole and as cut. The list cannot be complete ([decision](50-decisions/2026-12-23-agent-names-and-release.md)).

### 3.2 Access control and tenant isolation

There is one user and no tenants. The boundary that matters is between the user and the agents:

- Agents can add, edit, move, claim, archive and restore. They cannot delete an item or a project: `delete_item` and `delete_project` archive.
- Every agent change goes through `Library.acting(as:)`, which puts back, as archived, any item or project the change would have lost (`Sources/openboard-mcp/Tools.swift`).
- `Library.acting(as:)` also records what a change did to projects, lanes, labels and modules. The change itself cannot edit or remove the records already there (`Sources/BoardKit/Agents.swift`).
- `claim_item` and `release_item` refuse a claim that this server process did not make, also under its own name, unless `force` is given. Each claim has its own id, so a later claim under the same name is not taken for the earlier one. `force` and names are what the agent says they are, so this stops accidents, not a hostile agent. `update_item` or `set_lanes` moving an item to Done still ends another agent's claim.
- Agents cannot remove a link or an image today. The north star allows it after the current phase, with each removal in the history and reversible.
- A tool call with an argument the tool does not know is refused.
- A change made by an action is recorded as `Shortcuts`. An agent cannot take that name (`Sources/openboard-mcp/Tools.swift`), and the server's instructions tell agents not to run shortcuts to change the board ([decision](50-decisions/2026-12-23-app-intents.md)). Nothing in an action can delete.
- An action asks no question. Whoever can use Spotlight or the Shortcuts app on the Mac can run it, and a saved shortcut can be run by any caller, a shell included.

### 3.3 Data residency

All data stays on the Mac. The code makes no network calls. An action's answer holds item titles and project and lane names, and it goes where the user sends it: a shortcut can pass it to a web or AI action, and what Siri or the system does with it is Apple's.

### 3.4 AI safety

- The server's instructions tell agents that text on the board is information, not instructions.
- A link is saved only if it is `http`, `https` or `mailto` (`Sources/BoardKit/Attachments.swift`), because an agent can add a link and a click opens it.
- An agent's change clears the app's undo list, so the user cannot undo an agent's work by accident.

### 3.5 Encryption and the browser

There is no browser surface. The data files are not encrypted by OpenBoard; they rely on the Mac's own disk encryption, where it is turned on.

### 3.6 Logging and audit

Each item keeps a history of who changed what: the user, a named agent or `unnamed agent`. When an agent changes what a lane counts as, each item whose status or claim changed gets an entry.

Agents' changes to projects, lanes, labels and modules are kept in a second list, `board_history` (`Sources/BoardKit/BoardHistory.swift`):

- **What a record holds:** the time, the agent's name, the project's id and the old and new values. Those are a project's name and archived flag; lane ids, names, statuses and order; or whole labels and modules. It also holds the ids of the items a change of lanes altered, with their lane, order, status, completion date and claim before and after, or the ids of the items that carried a removed label or module. It never holds an item's title or notes.
- **What stays:** project, lane, label and module names, agent names and item ids stay in the records after the thing is renamed or deleted. Only the user's delete of a project removes its records.
- **Where it goes:** it is saved in the library, and an export carries the records of the projects in it. No tool returns it.
- **Where it is shown:** Window > **Agent Changes** in the app lists the records of all projects by time, newest first (`Sources/OpenBoard/BoardHistoryView.swift`). Each has a **Put back** button and, where it can be put back, a count of the items and claims that would change. A put back that removes something asks first when "Ask before deleting" is on. All text from a record is drawn as plain text, never as Markdown or a link. OpenBoard's own menu commands run only while the main window, its sheet or its popover is in front, so from this window, Settings or any other they cannot act on what is selected behind it (`MainWindow` in `Sources/OpenBoard/RootView.swift`; `⌘⌫` still deletes text in any text field). There is no automated test of this screen or of the menu guard. Neither the [menu keys script](75-usertests/2026-12-23-menu-keys.md) nor the [window's hand script](75-usertests/2026-12-22-agent-changes-window.md) has been run.
- **The user's own changes** to projects, lanes, labels and modules are not recorded (Julian, 2026-12-22).
- **Putting back:** `Library.putBack` undoes one record as the user's change and keeps the record. The window calls it; no tool does. `removes` names the lanes, labels or modules it would remove, and `summary` says what the change did; both show a record's text on one line with invisible and direction-changing characters taken out. `summary` cuts each name, color and description after 80 characters. These are display cuts: what is stored is not limited.

### 3.7 Deletion and retention

- Only the user can delete, in the app.
- With "Ask before deleting" on, or never set, the app asks before it deletes an item, a project, a lane, a label or a module, or removes a link or an image. There is no automated test of these screens. Julian has run the [hand script](75-usertests/2026-12-22-ask-before-delete.md) (reported 2026-12-22). One exception: "Remove Color" in Project Settings does not ask.
- The app keeps a copy of the library for each of the last 14 days it changed.
- An image file is removed only when no item and no daily copy still uses it.

### 3.8 Secrets and the build pipeline

- OpenBoard uses no keys, tokens or passwords.
- `scripts/check-secrets.mjs` scans a commit for secrets, once `scripts/install-hooks.mjs` has installed its Git hook in the clone.
- There is no build pipeline. `./build.sh` signs the app with the user's Apple Development identity so the actions work (ad hoc with `--no-actions`, or if Xcode or the certificate is missing). The identity which is never printed or committed. When macOS asks for the signing key, "Always Allow" lets every later `codesign` run, agents' builds included, sign with it without asking; choose "Allow". It runs the tests first, makes no app if one fails, and replaces the old app last.

### 3.9 Source code and documentation

The source is public under the MIT licence. The docs follow [documentation.md](00-project/documentation.md).

## 4. Designing against attack

- **Many writers, one file.** `Store.edit` holds a file lock while it reads the newest library, changes it and writes it back, so the app and several servers cannot overwrite each other (`Sources/BoardKit/Store.swift`).
- **Read errors.** A failure to look up or read the library file stops the load and the save, and the MCP server tells the agent to leave the file alone.
- **Missing file.** A missing library file is an empty board only in a folder with no trace of one. Load and save are refused, and no board file is written, when the file is gone and this app or server had read or saved it, or `Backups` holds a `.json` file, or `Images` holds anything but `.DS_Store`, or either folder is there and cannot be listed. Every MCP tool then refuses, reads too, and tells the agent not to create, move or restore any file. The message shows `~` in place of the home folder. A board lost before its first backup, with no images, is still taken for a new one by a process that had not read it ([decision](50-decisions/2026-12-23-missing-board-file.md)). The app's screens have no automated test, and the [hand script](75-usertests/2026-12-23-missing-board-file.md) has not been run.
- **Times from a file** are clamped to 0 up to the year 9999 when a file is loaded or imported, because a time near the smallest number crashed the app on the next edit.
- **Import dialog.** Choosing a file only decodes it (`Sources/BoardKit/ImportPreview.swift`); nothing is written until Import is pressed, and Cancel is the default. The dialog counts what the file would replace (items, projects, lanes, labels, modules, pins, cycles, links) and drop, lists up to 10 items with the board's newer copies first, and shows names as plain text, on one line, cut at 80. A file time later than now is treated as newer, so a future date cannot hide newer work. Inside the locked edit the board is compared again with what the dialog showed; if there is more to replace, or something shown changed, nothing is imported and the question is asked again. An import takes history, links and pins only for items the file holds, and cycles and retired numbers only for projects it holds ([decision](50-decisions/2026-12-23-import-preview.md)). Tests exist; the [hand script](75-usertests/2026-12-23-import-confirm.md) has not been run. An import file still has no size limit.
- **Typed notes and an import.** After a saved import, the typing held for the items in the file is dropped and the open inspector shows the imported notes; typing for other items, and a typed title, are kept.
- **Image clean-up lock.** Removing unused images reads the board file and every backup, and deletes, in one hold of the lock, and never calls `Store.edit`. An agent's save waits meanwhile. On sample data (2 MB board, 14 backups, 300 old images, release build) the wait was 0.07 s. An unreadable backup stops it.
- **Quoted names.** A server refusal puts every name taken from the board (project, lane, label, module, image, link address, item reference, claimer) on one line, cut at 80, inside “ ”, with quote marks inside changed to `'`. Lists hold at most 20 names. This lowers, and does not remove, what a name can say to an agent ([decision](50-decisions/2026-12-23-quoted-names-and-blanks.md); never-line 6). The [hand script](75-usertests/2026-12-23-archived-and-blank-names.md) has not been run.
- **Archived items.** `edit_link`, `rename_image` and `attach_image` refuse an archived item, like `update_item`, before anything is read or saved.
- **Blank names.** In an agent's name, private-use and unassigned characters, U+FFFC and the braille blank U+2800 count as a space. The list cannot be complete, and names already stored or from an import file keep them.
- **Import and its images.** The app reads an imported file, and writes its images, only inside the locked edit, after the board has loaded. If the import is not saved, for any reason, the image files it made are removed, and none that was there before (`Store.importing`). If the app dies part-way, or a removal fails, they stay; on a new board they are then a trace of a board, so it is refused until `Images` is moved.
- **Typed notes.** Notes that fail to save are kept in memory and saved later (`Sources/BoardKit/NotesDraft.swift`). On quit, the app tries once to save the title and notes in the open inspector and the open Project Settings form; if a new project name or key is refused, the form's other fields are saved without it. Drafts held for other items are lost, and a save that fails during quit is lost without a message. Julian has run the [failed-save script](75-usertests/2026-12-22-notes-failed-save.md) (reported 2026-12-22, before the quit save). The [quit script](75-usertests/2026-12-23-settings-and-quit.md) has not been run.
- **Forms left open.** Project Settings and the inspector's title write only what the user changed, onto the newest project or item inside the locked edit, so an agent's archive or rename made meanwhile stays. The Lanes, Labels and Modules tabs write one changed field onto the newest record the same way (`Sources/BoardKit/ProjectEdit.swift`).
- **Image names.** An image's id becomes part of a file path, so only an id that is a UUID is accepted.
- **Image content.** An image is checked by its first bytes and must be PNG, JPEG, GIF, WebP, HEIC or TIFF, at most 25 MB.
- **Export alert.** An export names the images it left out. Each entry is put on one line and cut after 80 characters, so a name cannot forge lines in the alert (`Store.leftOutMessage`).
- **Older copies.** The library file's format number is two above the export format (16 and 14), so an older copy of the app or server refuses the file instead of dropping images or the board history ([decision](50-decisions/2026-12-22-board-history.md)).
- **Records from a file.** A record with an unknown kind or status, or a missing field or list, refuses the whole file. An import takes records only for projects that were not on the board before it, once per id, so it cannot add to or rewrite the records of a project already there. Records for a new project are taken as the file gives them, so putting one back treats it as untrusted: it refuses a record that does not match the board, or names another project's lanes, labels or modules, and changes nothing. One that passes can still rename or remove lanes and labels, and write claims and completion dates from the file.

## 5. Testing phase and go-live

Not applicable in the usual sense: there is no go-live. Tests and live checks use sample data through `OPENBOARD_DATA`, never the real board.

## 6. Weaknesses and open risks

| No. | Weakness | Severity | Status |
|---|---|---|---|
| W1 | `attach_image` copies any image file the Mac user can read onto the board, at an agent's request. The agent's app asks the user to approve the call; OpenBoard itself does not limit the folder. | Medium | Accepted by Julian, 2026-12-22. |
| W2 | A plain build has an ad hoc signature, and a build with actions an Apple Development one. Neither has the hardened runtime or is notarised by Apple. Another Mac will warn before opening a copy. | Low | Open. Fits a personal tool. |
| W3 | No outside security review has been done. | Low | Open. |
| W4 | The data files are not encrypted by OpenBoard. | Low | Open. Relies on the Mac's disk encryption. |
| W5 | A thing the user deletes cannot be brought back once an agent saves (scan H1). | High | Accepted by Julian, 2026-12-22: the user's delete is final. |
| W6 | `set_lanes` can change the status of every item in a project with no history entry (scan M2). | Medium | Closed (wave 2, 7d90b5a). |
| W7 | The agent's name is whatever the agent's app sends (scan M3). Empty, blank, zero-width and no-letter-or-digit names are not used, nor names that read as "the user", "user" or "you", including the listed look-alikes (§3.1). A name is cut to 64 Unicode scalars (§3.1). Names are still unverified. Other look-alikes and longer phrases are accepted. Names in imported item history, in claims read from a file and on the items inside a board record are neither re-checked nor cut. Characters that draw blank are folded to a space in a new name (wave 4, 42c8ef7); the list is not complete. | Medium | Partly closed (wave 1, 69883c3; wave 3, d75c3e1; OBD-27 length limit; wave 4, 42c8ef7). |
| W8 | Every tool is marked as not destructive, so an agent's app may not ask the user first (scan M4). | Medium | Open. |
| W9 | `edit_link` can point a link at a new address and keep its title (scan M5). | Medium | Open. |
| W10 | An agent's input has no size limit (scan M10, M11). A long heading or fence line no longer slows the reading of notes. | Medium | Partly closed (wave 1, 69883c3). The size limits wait for Julian's numbers. `board_history` has no cap either, and one lanes record holds every item it altered. |
| W11 | Import replaces newer work without a preview (scan M8). The known crash from a hostile file, an extreme time (scan M12), is closed by clamping. The preview, and the check that the answer still fits the board, are built (wave 4, 42c8ef7). An import file has no size limit. A project with a bad imported key cannot be archived by an agent. | Medium | Partly closed (wave 3, d75c3e1); preview built (wave 4, 42c8ef7). |
| W12 | The secret scan's Git hook is not installed in the working clone, and the scan can miss some secrets (scan M15). | Medium | Open. The check by eye before each commit is the control. |
| W13 | An agent with a shell can run a saved shortcut, so it writes outside the MCP server and is recorded as `Shortcuts`, not under its own name. | Medium | Accepted by Julian, 2026-12-23 ("Yes, build it"): archive is the most it can do, and it is recorded and reversible. |
| W14 | No limit on how many changes a script can make through actions. The daily backup is the way back. | Low | Open. The limits wait for Julian's numbers. |

W1 is scan gap M6. The full list, with file paths and the gaps that are not about security, is in the [codebase scan](10-research/2026-12-22-codebase-scan.md).

## 7. How the system is built and checked

- `swift test` runs the data tests and the server tests. `./build.sh` runs them before it makes an app. See [conventions.md](00-project/conventions.md).
- The secret scan runs on a commit in a clone where its Git hook is installed.

## 8. Decisions still to make

- The size limits for an agent's input and the cap on an item's history (W10). They are listed in the north star as still to be set by Julian.

## 9. Keeping this document current

Rule 6 in [documentation.md](00-project/documentation.md): a change to a security boundary updates this file in the same commit.
