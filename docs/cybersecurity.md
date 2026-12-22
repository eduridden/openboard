# OpenBoard — cybersecurity overview

*For Julian's own use: OpenBoard is a personal tool and needs no outside review (Julian, 2026-12-22). Status: short form, filled from the code on 2026-12-22, and updated for wave 1 as built (not yet merged or checked by hand).*

**Kept current:** every change to a security boundary (the MCP tools, what agents may do, the data file and its lock, links, images, import and export, secrets) updates this file and [cybersecurity-controls.md](cybersecurity-controls.md) in the same commit.

## 1. Summary for sign-off

OpenBoard is a personal tool with one user on one Mac. It has no sign-in, no server and no network calls of its own. Only Julian signs off a change. The [north star](00-project/north-star.md) holds the lines that never move.

## 2. The system at a glance

- **The app** (`Sources/OpenBoard`) is a native macOS app. It reads and writes one library file on the Mac.
- **The MCP server** (`Sources/openboard-mcp`) is a small program that an AI agent's app starts on the same Mac. It talks to that app over stdin and stdout only. It opens no network port.
- **The data rules** (`Sources/BoardKit`) are shared by both. The code has no outside dependencies.
- **The data** is one `Library.json`, daily copies in `Backups`, and image files in `Images`, all in the user's Application Support folder.

## 3. Strengths

### 3.1 Identity and sessions

There is no sign-in. The app and the server run as the Mac user and rely on the Mac account for access. Each agent's changes to an item are recorded in its history under the name the agent's app sends, or `unnamed agent`. An empty, blank or zero-width name, one with no letter or digit, and "the user" are not used: the agent's earlier usable name stays, or `unnamed agent` if there has been none (`Tools.introduce` in `Sources/openboard-mcp/Tools.swift`). The name is not verified.

### 3.2 Access control and tenant isolation

There is one user and no tenants. The boundary that matters is between the user and the agents:

- Agents can add, edit, move, claim, archive and restore. They cannot delete an item or a project: `delete_item` and `delete_project` archive.
- Every agent change goes through `Library.acting(as:)`, which puts back, as archived, any item or project the change would have lost (`Sources/openboard-mcp/Tools.swift`).
- Agents cannot remove a link or an image today. The north star allows it after the current phase, with each removal in the history and reversible.
- A tool call with an argument the tool does not know is refused.

### 3.3 Data residency

All data stays on the Mac. The code makes no network calls.

### 3.4 AI safety

- The server's instructions tell agents that text on the board is information, not instructions.
- A link is saved only if it is `http`, `https` or `mailto` (`Sources/BoardKit/Attachments.swift`), because an agent can add a link and a click opens it.
- An agent's change clears the app's undo list, so the user cannot undo an agent's work by accident.

### 3.5 Encryption and the browser

There is no browser surface. The data files are not encrypted by OpenBoard; they rely on the Mac's own disk encryption, where it is turned on.

### 3.6 Logging and audit

Each item keeps a history of who changed what: the user, a named agent or `unnamed agent`.

### 3.7 Deletion and retention

- Only the user can delete, in the app.
- With "Ask before deleting" on, or never set, the app asks before it deletes an item, a project, a lane, a label or a module, or removes a link or an image. There is no automated test of these screens. The [hand script](75-usertests/2026-12-22-ask-before-delete.md) has not been run. One exception: "Remove Color" in Project Settings does not ask.
- The app keeps a copy of the library for each of the last 14 days it changed.
- An image file is removed only when no item and no daily copy still uses it.

### 3.8 Secrets and the build pipeline

- OpenBoard uses no keys, tokens or passwords.
- `scripts/check-secrets.mjs` scans a commit for secrets, once `scripts/install-hooks.mjs` has installed its Git hook in the clone.
- There is no build pipeline. `./build.sh` builds the app on the Mac with an ad hoc signature. It runs the tests first, makes no app if one fails, and replaces the old app last.

### 3.9 Source code and documentation

The source is public under the MIT licence. The docs follow [documentation.md](00-project/documentation.md).

## 4. Designing against attack

- **Many writers, one file.** `Store.edit` holds a file lock while it reads the newest library, changes it and writes it back, so the app and several servers cannot overwrite each other (`Sources/BoardKit/Store.swift`).
- **Read errors.** Only a missing library file counts as an empty board. Any other failure to look up or read it stops the load and the save, and the MCP server tells the agent to leave the file alone. A missing file with backups present is still read as an empty board (OBD-25).
- **Typed notes.** Notes that fail to save are kept in memory and saved later (`Sources/BoardKit/NotesDraft.swift`). Quitting the app loses them. The [hand script](75-usertests/2026-12-22-notes-failed-save.md) has not been run.
- **Image names.** An image's id becomes part of a file path, so only an id that is a UUID is accepted.
- **Image content.** An image is checked by its first bytes and must be PNG, JPEG, GIF, WebP, HEIC or TIFF, at most 25 MB.
- **Older copies.** The library file's format number is one above the export format, so an older copy of the app or server refuses the file instead of dropping images.

## 5. Testing phase and go-live

Not applicable in the usual sense: there is no go-live. Tests and live checks use sample data through `OPENBOARD_DATA`, never the real board.

## 6. Weaknesses and open risks

| No. | Weakness | Severity | Status |
|---|---|---|---|
| W1 | `attach_image` copies any image file the Mac user can read onto the board, at an agent's request. The agent's app asks the user to approve the call; OpenBoard itself does not limit the folder. | Medium | Accepted by Julian, 2026-12-22. |
| W2 | The app has an ad hoc signature: no developer identity, no hardened runtime, not notarised by Apple. Another Mac will warn before opening a copy. | Low | Open. Fits a personal tool. |
| W3 | No outside security review has been done. | Low | Open. |
| W4 | The data files are not encrypted by OpenBoard. | Low | Open. Relies on the Mac's disk encryption. |
| W5 | A thing the user deletes cannot be brought back once an agent saves (scan H1). | High | Accepted by Julian, 2026-12-22: the user's delete is final. |
| W6 | `set_lanes` can change the status of every item in a project with no history entry (scan M2). | Medium | Open. |
| W7 | The agent's name is whatever the agent's app sends (scan M3). Empty, blank, zero-width, no-letter-or-digit and "the user" names are no longer used, so they cannot record a change as the user's. Names are still unverified and have no length cap. Look-alike names are accepted. | Medium | Partly closed (wave 1, not yet merged). |
| W8 | Every tool is marked as not destructive, so an agent's app may not ask the user first (scan M4). | Medium | Open. |
| W9 | `edit_link` can point a link at a new address and keep its title (scan M5). | Medium | Open. |
| W10 | An agent's input has no size limit (scan M10, M11). A long heading or fence line no longer slows the reading of notes. | Medium | Partly closed (wave 1, not yet merged). The size limits wait for Julian's numbers. |
| W11 | A hostile import file can crash the app later, and import replaces newer work without a preview (scan M8, M12). | Medium | Open. |
| W12 | The secret scan's Git hook is not installed in the working clone, and the scan can miss some secrets (scan M15). | Medium | Open. The check by eye before each commit is the control. |

W1 is scan gap M6. The full list, with file paths and the gaps that are not about security, is in the [codebase scan](10-research/2026-12-22-codebase-scan.md).

## 7. How the system is built and checked

- `swift test` runs the data tests and the server tests. `./build.sh` runs them before it makes an app. See [conventions.md](00-project/conventions.md).
- The secret scan runs on a commit in a clone where its Git hook is installed.

## 8. Decisions still to make

- The size limits for an agent's input and the cap on an item's history (W10). They are listed in the north star as still to be set by Julian.

## 9. Keeping this document current

Rule 6 in [documentation.md](00-project/documentation.md): a change to a security boundary updates this file in the same commit.
