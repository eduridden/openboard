# OpenBoard — cybersecurity overview

*For the Head of Cyber. Status: draft, part-filled from the code on 2026-12-22. Sections marked "to be written" are open.*

**Kept current:** every change to a security boundary (the MCP tools, what agents may do, the data file and its lock, links, images, import and export, secrets) updates this file and [cybersecurity-controls.md](cybersecurity-controls.md) in the same commit.

## 1. Summary for sign-off

To be written with Julian. OpenBoard is a personal tool with one user on one Mac. It has no sign-in, no server and no network calls of its own.

## 2. The system at a glance

- **The app** (`Sources/OpenBoard`) is a native macOS app. It reads and writes one library file on the Mac.
- **The MCP server** (`Sources/openboard-mcp`) is a small program that an AI agent's app starts on the same Mac. It talks to that app over stdin and stdout only. It opens no network port.
- **The data rules** (`Sources/BoardKit`) are shared by both. The code has no outside dependencies.
- **The data** is one `Library.json`, daily copies in `Backups`, and image files in `Images`, all in the user's Application Support folder.

## 3. Strengths

### 3.1 Identity and sessions

There is no sign-in. The app and the server run as the Mac user and rely on the Mac account for access. Each agent's changes are recorded in the item's history under the agent's name.

### 3.2 Access control and tenant isolation

There is one user and no tenants. The boundary that matters is between the user and the agents:

- Agents can add, edit, move, claim, archive and restore. They cannot delete an item or a project: `delete_item` and `delete_project` archive.
- Every agent change goes through `Library.acting(as:)`, which puts back, as archived, any item or project the change would have lost (`Sources/openboard-mcp/Tools.swift`).
- Agents cannot remove a link or an image.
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

Each item keeps a history of who changed what, the user or a named agent.

### 3.7 Deletion and retention

- Only the user can delete, in the app.
- The app keeps a copy of the library for each of the last 14 days it changed.
- An image file is removed only when no item and no daily copy still uses it.

### 3.8 Secrets and the build pipeline

- OpenBoard uses no keys, tokens or passwords.
- `scripts/check-secrets.mjs` scans every commit through a Git hook.
- There is no build pipeline. `./build.sh` builds the app on the Mac and signs it for that Mac only.

### 3.9 Source code and documentation

The source is public under the MIT licence. The docs follow [documentation.md](00-project/documentation.md).

## 4. Designing against attack

- **Many writers, one file.** `Store.edit` holds a file lock while it reads the newest library, changes it and writes it back, so the app and several servers cannot overwrite each other (`Sources/BoardKit/Store.swift`).
- **Image names.** An image's id becomes part of a file path, so only an id that is a UUID is accepted.
- **Image content.** An image is checked by its first bytes and must be PNG, JPEG, GIF, WebP, HEIC or TIFF, at most 25 MB.
- **Older copies.** The library file's format number is one above the export format, so an older copy of the app or server refuses the file instead of dropping images.

## 5. Testing phase and go-live

Not applicable in the usual sense: there is no go-live. Tests and live checks use sample data through `OPENBOARD_DATA`, never the real board.

## 6. Weaknesses and open risks

| No. | Weakness | Severity | Status |
|---|---|---|---|
| W1 | `attach_image` copies any image file the Mac user can read onto the board, at an agent's request. The agent's app asks the user to approve the call; OpenBoard itself does not limit the folder. | Low | Open. Accepted so far; to be confirmed by Julian. |
| W2 | The app is signed for the one Mac only. It is not notarised by Apple, so another Mac will warn before opening a copy. | Low | Open. Fits a personal tool. |
| W3 | No outside security review has been done. | Low | Open. |
| W4 | The data files are not encrypted by OpenBoard. | Low | Open. Relies on the Mac's disk encryption. |

## 7. How the system is built and checked

- `swift test` runs the data tests and the server tests. See [conventions.md](00-project/conventions.md).
- The secret scan runs on every commit.

## 8. Decisions TASC still needs to make

- Whether this personal tool needs the full review and the controls mapping.
- Whether W1 stays accepted, or `attach_image` is limited to named folders.

## 9. Keeping this document current

Rule 6 in [documentation.md](00-project/documentation.md): a change to a security boundary updates this file in the same commit.
