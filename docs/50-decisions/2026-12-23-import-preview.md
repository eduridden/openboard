# An import says what it will change before it writes

2026-12-23 · Status: accepted in part — Julian's go was to start the fixes in the [wave 4 scope brief](../60-plans/2026-12-23-solid-wave-4-brief.md). OBD-5, OBD-28, OBD-37 and the no-number part of OBD-23

OBD-37 (the limit on what a file may bring) was added during the build, and Julian confirmed it stays (2026-12-23). Julian was not asked about these choices. The build took them:

- the dialog is shown when the file replaces or drops anything (the brief's default for its question 2);
- "newer" is judged as below (question 4);
- only the held typing of items in the imported file is dropped (question 1);
- the newer items are listed first, so that the cut at 10 does not hide them;
- the wording of the dialog.

## Context

Choosing a file imported it at once. Items with the same id were replaced, items the file could not keep were dropped, and nothing said so. A file could also carry records about items and projects it did not hold, and those were written to the board. Typed, unsaved notes were held over an import and written back at the next save.

## Decision

**Choosing a file only reads it.** `ImportPreview` is made from the file's bytes and the board. Nothing is written until the user presses Import. A file that changes nothing already on the board, and drops nothing, is imported at once. Cancel is the default button.

**What a file may bring.** History, links and item pins are taken only for items the file holds, and cycles and retired numbers only for projects it holds. A link to an item outside the file is left out. Board history is still taken only for new projects.

**What is asked about.** Every record on the board that the import would replace by id: items, projects, lanes, labels, modules, pins, cycles and links; a project whose next item number it would raise; and items the file would drop (a repeated id after the first, or an item of a project that is not in the file).

**Newer** means the board's copy was changed after the file's. Each side's time is its latest history entry, or the item's creation when it has no history. A change that leaves no history entry, such as a move inside a lane, does not count. A file time later than now is not believed: the board's copy then counts as newer.

**The answer counts only for what was shown.** Inside the locked edit, before anything is written, the board is compared again with the bytes being imported. If there is more to replace, or something shown has changed, nothing is imported and the question is asked again. `Store.importing` cannot be called without a preview.

**Typed notes.** After a saved import, the held typing of every item in the file is dropped, and an open inspector shows the imported notes. A cancelled or failed import drops none. A typed title is not dropped.

**Image clean-up** reads the board file and the backups, and deletes, in one hold of the lock.

## Consequences

- Importing your own export always asks.
- An agent working on an item that the file replaces can bring the question back.
- There is still no limit on the size of an import file. The number is Julian's to set.
