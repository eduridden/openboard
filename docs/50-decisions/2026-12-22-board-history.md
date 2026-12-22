# Board history, and format 16

2026-12-22 · Status: proposed — the design in the [wave 2 scope brief](../60-plans/2026-12-22-solid-wave-2-brief.md), taken by the build. Julian chose to record agents' project changes and not to record the user's own.

## Context

Agents' changes to projects, lanes, labels and modules left no record. Item history can't hold them: each of its entries must name an item, a file with one that does not reads as damaged, and a save drops entries whose item is gone. A format 15 copy of the app or server writes only the lists it knows, so it would also drop a new one.

## Decision

- The records go in a new list, `board_history`, with a type of its own. Item history does not change shape.
- The library format becomes 16. Exports stay format 14 and carry `board_history` as an extra key.
- A record holds the old and new values, so it can be put back without a copy of the board.
- A record with an unknown kind or status, or a missing field or list, refuses the whole file.
- An import takes records only for projects that were not on the board before it.
- An agent creating, archiving or restoring a project is recorded (Julian, 2026-12-22).
- The user's own changes are not recorded (Julian, 2026-12-22, the default).
- A record is put back by `Library.putBack(_:)`, which no tool calls. It refuses, changing nothing, unless what the record changed is still as the change left it, so records of one thing go back newest first. Nothing marks a record as put back.
- Putting back trusts nothing in a record. It checks ids, names and projects, ignores items that are gone or elsewhere, clamps numbers and dates, and applies all or nothing.
- An item goes back to its old values only if its lane, status, completion date and claim are as the change left them. Its place in a lane does not count, because any move in the lane renumbers the others.
- An item that keeps its newer values still takes what its lane counts as, and keeps its claim, even when the lane counts as Done again.
- Putting back a created module also removes sidebar pins to it, as the user's own delete does. Records do not hold pins, so pins that went with a removed module do not come back. The app pins only items; a module pin can only come from an imported file.
- A record's `summary` and `removes` show its text on one line, with invisible and direction-changing characters taken out.

## Consequences

- A wave 1 app says to open the newer app. A server from an older build refuses every tool call, reads included, and changes nothing. A build from before wave 1 refuses too, but advises putting back a backup: do not follow it.
- To install: quit the app and all three agent apps, run `./build.sh`, reopen them.
- The first save copies the file to `Backups/Before format 16.json`. That copy is written once only. Going back to an older build means putting it back and losing the work done since.
- A wave 1 build that imports a wave 2 export drops the records without saying so. So does the original OpenBoard.
- The records have no size cap. The cap is Julian's number, still to be set.
- Because the user's own changes are not recorded, a rename or reorder of a lane by the user will stop earlier agent lanes records of that project from being put back.
