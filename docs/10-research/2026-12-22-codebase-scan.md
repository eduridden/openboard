# Codebase scan, 2026-12-22

A read-only scan of the whole codebase, done with Julian's yes before the north star interview. Its purpose is to find the gaps the north star must guard against. It fixes nothing: each fix is a later plan.

**How it was done.** Three reviewers each read one area in full: the data rules (`Sources/BoardKit`), the MCP server (`Sources/openboard-mcp`), and the app, tests and docs. Nothing was built or run, apart from `swift test` (55 tests pass) and two small timing snippets. The real board was not read.

**Result.** No critical gap. One high gap, which Julian has since accepted (see H1). No key, token or password in any tracked file or in the two rewrite commits. The rule that agents never delete an item or a project holds everywhere the scan looked.

## High

| No. | Gap | Where | Why it matters |
|---|---|---|---|
| H1 | A thing the user deletes cannot be brought back once an agent saves. An agent's save clears undo, a delete removes the item and its history for good, and the day's backup is the file from before the day's first save. | `Sources/OpenBoard/AppModel.swift:140`, `Sources/BoardKit/Store.swift:103`, `Sources/BoardKit/Library.swift:174`, `:399` | Agents save often, so undo is rarely there. Something made and deleted on the same day is in no backup. **Accepted by Julian, 2026-12-22: the user's delete is final ([decision](../50-decisions/2026-12-22-north-star.md)).** |

## Medium

| No. | Gap | Where | Why it matters |
|---|---|---|---|
| M1 | Any error while checking for the library file is read as "no file yet". The next save would write an empty library over the real one, with no backup. The trigger is unconfirmed. | `Sources/BoardKit/Store.swift:79` | It is the one path the scan found to silent loss of the whole board. |
| M2 | `set_lanes` can give every item in a project a new status, clear completion dates, end claims and remove lane names and order, with no history entry. | `Sources/openboard-mcp/Tools.swift:387`, `:593`, `Sources/BoardKit/Library.swift:203` | Agents cannot delete items, but this changes many at once and only a backup undoes it. |
| M3 | The agent's name is whatever the agent's app sends, and may be empty. An empty name records the change as the user's, and a notes rewrite then merges into the user's own history entry. | `Sources/openboard-mcp/Server.swift:53`, `Sources/BoardKit/Library.swift:441` | The history is the record of who did what, and the only way back for notes. |
| M4 | Every tool tells the agent's app that it is not destructive, including `set_lanes`, a full notes rewrite and `edit_link`. | `Sources/openboard-mcp/Tools.swift:68` | The safety model leans on the agent's app asking the user. This hint invites it not to ask. |
| M5 | `edit_link` can point an existing link at a new address and keep its title. | `Sources/openboard-mcp/Tools.swift:234` | In effect it removes a link, which agents must not do, and the app shows the trusted title. The history keeps the old address. |
| M6 | `attach_image` copies any image file the Mac user can read onto the board, follows symlinks, and its error text shows whether a path exists. Only real image files pass. | `Sources/openboard-mcp/Tools.swift:264` | Planted text on the board could lead an agent to attach a private screenshot, which other agents can then view. **Accepted by Julian, 2026-12-22 ([decision](../50-decisions/2026-12-22-north-star.md)).** |
| M7 | Notes being typed can be lost. After a failed save the editor treats the unsaved text as saved. The merge with an agent's notes is worked out before the lock is taken, so an agent's addition in that moment is overwritten. | `Sources/OpenBoard/InspectorView.swift:165`, `:173` | Either the user's typing or the agent's note goes missing without a word. |
| M8 | Import replaces every project and item with the same id, and drops their history, with no preview. | `Sources/BoardKit/BoardFile.swift:105` | Importing an older export rolls newer work back without a warning. |
| M9 | Every load failure tells the user to put back a backup, including "from a newer OpenBoard". | `Sources/OpenBoard/RootView.swift:94` | Following that advice after a rebuild throws away what the newer server wrote. |
| M10 | The Markdown heading pattern slows down sharply on one long line: about 3 seconds at 8,000 characters. | `Sources/BoardKit/Markdown.swift:73` | Agents write notes, so one long line can freeze the notes view. |
| M11 | Nothing limits how large an agent's input is, and every notes edit stores the full old and new text in the history. | `Sources/openboard-mcp/Tools.swift:167`, `Sources/BoardKit/Library.swift:312` | The library file is rewritten on every save, so a looping agent makes the board slow for everyone. |
| M12 | A time value near the smallest possible number in an imported file crashes the app when that item is next edited. | `Sources/BoardKit/Library.swift:443` | A bad import file should be refused, not crash the app later. |
| M13 | Export leaves out an image it cannot read and says nothing. | `Sources/BoardKit/Attachments.swift:142` | The README says one file moves everything. A person using export as a backup loses pictures unknowingly. |
| M14 | Delete in the Archived Items sheet deletes at once and ignores the "Ask before deleting" setting. Removing a link, image, label, module or lane has no confirmation. | `Sources/OpenBoard/ItemSheets.swift:96`, `Sources/OpenBoard/AttachmentViews.swift:63`, `Sources/OpenBoard/ProjectSheets.swift:181` | With H1, a slip here cannot be taken back. |
| M15 | The secret scan's Git hook is not installed in the working clone, and the scan script can miss some secrets (odd file names, UTF-16 text, some key formats, skipped file types). The script is the standard template's, unchanged. | `scripts/install-hooks.mjs`, `scripts/check-secrets.mjs` | The repository is public. The check by eye before each commit is the real control until this is fixed. |

## Low

- **The archive rule guards ids only.** Lanes, labels, modules and the text of notes and links are not put back if an agent's change loses them. Changes to lanes, labels and modules are in no history. (`Sources/BoardKit/Agents.swift:18`)
- **The rules live in the callers.** `Library.update` and `add` do not check a link's scheme or an image's id themselves. Every caller found does. (`Sources/BoardKit/Library.swift:301`)
- **Archived things stay editable** through `edit_link`, `rename_image` and `attach_image`. `release_item` has no owner check. (`Sources/openboard-mcp/Tools.swift:208`, `:331`)
- **Board text in refusals.** A refusal message puts names from the board straight into the server's own sentence. The "information, not instructions" line is only in the server's opening instructions. (`Sources/openboard-mcp/Names.swift:12`)
- **Settings sheets save an old copy.** Closing Project Settings can undo a change an agent made while it was open. (`Sources/OpenBoard/ProjectSheets.swift:151`)
- **Quitting.** There is no quit hook, so notes typed in the last second before quitting depend on the editor closing cleanly. Unconfirmed.
- **Import limits.** No size limit on an import file. Items whose project is missing are dropped silently. (`Sources/BoardKit/BoardFile.swift:145`)
- **Image clean-up** reads the library as raw text without the lock. A half-written file could cost an image. (`Sources/BoardKit/Attachments.swift:113`)
- **Backups** sit on the same disk and are pruned by file name, so a wrong clock can keep or drop the wrong copy. (`Sources/BoardKit/Store.swift:103`)
- **Accessibility.** Board cards cannot take keyboard focus, though the list view and Quick Open give a keyboard path. Two buttons do not name what they act on. Reduce Motion is not checked. (`Sources/OpenBoard/ItemCard.swift:39`)
- **Build.** The version number lives in three places. `build.sh` does not run the tests. There is no hardened runtime, no lint and no pipeline. A comment says format 14 where the format is 15. (`Sources/BoardKit/Library.swift:10`)
- **README.** "Without overwriting each other's changes" is true between agents. In the app, typing can win over an agent's notes edit that is not an addition at the end. (`Sources/BoardKit/Agents.swift:70`)

## Tests

Rules with a test that could fail: the lock with eight writers, a corrupt file left untouched, the daily backup, the copy before a format change, an agent's delete becoming an archive, image ids that are not UUIDs, link schemes when a link is made, the image type check, and Markdown checkboxes.

Rules with no test:

- Agents cannot remove a link or an image.
- Every agent write goes through `Library.acting(as:)` (nothing stops a new tool from skipping it).
- `set_lanes` keeps history and completion dates.
- An empty or changed agent name.
- A stored link with a refused scheme, and `edit_link` with one.
- Backups pruned to 14, and a failed backup.
- An older copy refusing a newer file: the test named for this only checks that the number is 15. (`Tests/BoardKitTests/AttachmentTests.swift:129`)
- Import over newer work, export with an unreadable image, and a hostile import file.
- The notes editor's save and merge, which live in the app where nothing tests them.

## Strengths confirmed

- An agent's delete archives and says so, and a change that would lose an item or a project puts it back as archived. (`Sources/BoardKit/Agents.swift:7`, `Sources/openboard-mcp/Tools.swift:444`)
- Every agent write goes through one place, and every app edit goes through `AppModel.edit`. (`Sources/openboard-mcp/Tools.swift:439`, `Sources/OpenBoard/AppModel.swift:45`)
- Every save takes the lock and reads the newest file inside it. (`Sources/BoardKit/Store.swift:61`)
- A corrupt file or a newer format is refused and left untouched. (`Sources/BoardKit/BoardFile.swift:41`)
- Links are `http`, `https` or `mailto` only, checked when made, when loaded and when clicked. (`Sources/BoardKit/Attachments.swift:22`)
- The server writes nothing to a log, and no tracked file holds a personal detail, a home-folder path or real board data.

## Not checked

- Behaviour at run time: nothing was run except the tests, so focus, quit and power-loss behaviour are unverified.
- How the agents' apps ask the user to approve a tool call.
- How the system image decoder handles a hostile image.
- Real VoiceOver use.
- The original project's history before the rewrite, beyond a search for file names that look like secrets.
