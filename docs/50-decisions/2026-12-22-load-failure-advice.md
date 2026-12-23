# What OpenBoard advises when it can't open the data file

2026-12-22 · Status: proposed — the default named in the [wave 1 scope brief](../60-plans/2026-12-22-solid-wave-1-brief.md), taken by the build. It waits for Julian.

## Context

The load-failure screen told the user to put back a copy from the Backups folder, whatever had gone wrong. For a file saved by a newer OpenBoard, or a file that is there but can't be read (a permission or disk error), following that advice would replace a good file with an older one.

## Decision

The screen picks its advice from the kind of error, never from the message text.

- **The file is damaged** (it can't be decoded, or it isn't an OpenBoard file): put back a copy from the Backups folder.
- **The file is from a newer OpenBoard:** quit this copy and open the newer one.
- **The file is missing** from a folder that had a board (added 2026-12-23): the reason says how to put a backup back or start afresh ([record](2026-12-23-missing-board-file.md)).
- **Anything else:** say the file hasn't been changed and show the reason. No backup advice.

## Consequences

- A new kind of load failure gets no backup advice unless the code marks it as damage.
- For the third case the user has only the reason to go on.
