# A missing board file is refused, not taken for a new board

2026-12-23 · Status: accepted in part — Julian approved the [wave 3 scope brief](../60-plans/2026-12-23-solid-wave-3-brief.md): a missing file is refused, and a time out of range is brought into range, not refused. OBD-25, and the times part of OBD-9

Julian was not asked about these choices. The build took them:

- a file in `Images` alone, with no backup, counts as a trace of a board (the brief's default for its question 5);
- the range a time is brought into: 0 up to 253402000000000, the year 9999;
- the wording of the message;
- a refused new board: a folder that has such a trace is not taken for a new one, even when the person meant to start a board there.

## Context

With no `Library.json`, the app and the server loaded an empty board, and the next save wrote it. A moved or lost file became a lost board. Separately, a time near the smallest number a file can hold crashed the app on the user's next title or notes edit of that item.

## Decision

**A missing file is a new board only in a folder with no trace of one.** Loading and saving are refused, and nothing is written, when `Library.json` is not there and any of these is true:

- this app or server had already read or saved the file;
- `Backups` holds a `.json` file;
- `Images` holds anything but `.DS_Store`;
- `Backups` or `Images` is there and can't be listed.

`.DS_Store`, `Library.lock` and an empty `Backups` folder are still a new board. The check is made when the board is loaded, not when an image is saved or a board is exported. The message says the file is missing, how to put a backup back and how to start afresh. Agents also get: "Tell the user. Don't create, move or restore any file yourself."

The app reads an imported file, images and all, only after the board has loaded, so an import on a missing board writes nothing.

**Times from a file are clamped, not refused**, to 0 up to 253402000000000 (the year 9999), when a file is loaded or imported. Refusing would also lock a board that already holds such a time.

## Consequences

- After starting afresh, a running app or agent server that had read the board still refuses. Quit OpenBoard and the agent apps, then open them again.
- A board lost before its first backup, with no images, is still taken for a new one by a process that had not read it.
- An import writes its images before the board file. If it is not saved, the image files it made are removed, and no file that was there before. If the app dies in between, or a removal fails, they stay, and on a new board it is then refused until `Images` is moved. A server that looks during an import onto a new board is refused once.
- Clamped times replace the file's values at the next save. The daily backup keeps the old ones.
