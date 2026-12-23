# Releasing a claim, and names that read as the person

2026-12-23 · Status: accepted in part — Julian approved the [wave 3 brief](../60-plans/2026-12-23-solid-wave-3-brief.md): releasing an earlier conversation's claim needs `force`, and "user", "you" and listed look-alikes are refused. How a claim is told apart, the exact list and the wording are proposed by the builder. Julian chose the length limit (2026-12-23): 64 characters, and a longer name is cut, not refused. It replaces the "not usable" rule for "the user" and the "remembered with the name" line of [the earlier record](2026-12-22-agent-with-no-name.md).

## Context

`release_item` ended any agent's claim with no check (OBD-26). Only the exact text "the user" was refused as a name, so "user", "you", "the.user" and Cyrillic or Greek spellings could pass for the person in the history (OBD-27, OBD-32).

## Decision

**Claims**

- `release_item` uses the rule of `claim_item`: a claim this server process did not make is refused, also under its own name, unless `force` is given. An unclaimed item behaves as before.
- **Each claim has its own id,** stored in the item's `agent_session` (it held the word `working` before). A process remembers the ids of its claims, so a later claim under the same name is not taken for its own.
- A forced takeover under the same name ends the old claim and makes a new one, so the history has both entries.
- Put back in Agent Changes compares the claim's id too. An item released and claimed again under the same name after a change of lanes keeps the newer claim and is not restored; its status still follows what its lane counts as.

**Names**

**Length.** A name is cut to its first 64 Unicode scalars, after the spaces around it are removed, and again loses any space the cut leaves at the end. Scalars are counted, not characters as they are drawn, because one drawn character can carry thousands of accents. `Library.usableName` does this, so the server's name for an agent, its claims, its history entries and its board records are the same cut name.

A name is recorded as `unnamed agent` when its letters and digits alone read `theuser`, `user` or `you`, whether whole or as cut, or when what is left after the cut has no letter or digit. Apart from the cut, only the comparison changes a name. To compare:

1. Keep what can be seen, then split width, style and accented forms into plain letters (Unicode NFKD) and drop all but letters and digits.
2. Read these look-alikes as the Latin letter. All are code points, U+:

| Letter | Cyrillic | Greek |
|---|---|---|
| t | 0422, 0442 | 03A4, 03C4 |
| h | 041D, 043D, 04BA, 04BB | 0397 |
| e | 0415, 0435 | 0395, 03B5 |
| u | | 03C5 |
| s | 0405, 0455 | |
| r | 0433 | |
| y | 0423, 0443, 04AE, 04AF | 03A5, 03B3 |
| o | 041E, 043E | 039F, 03BF |

3. Ignore case, without regard to the Mac's language.

## Consequences

- **The list cannot be complete.** Other scripts, other look-alikes (such as Latin small capitals or a digit for a letter) and longer phrases get through.
- A name that only reads like "user" or "you" in these ways is refused.
- Board records are renamed when read, by the new rule. Item history entries stay as written.
- After an agent's app restarts, or after this update, releasing an earlier claim needs `force`.
- `force` and names are self-declared: these checks stop accidents, not a hostile agent.
- `update_item` or `set_lanes` moving an item to Done still ends another agent's claim.
- The cut can end inside a combined character, such as an emoji made of several. Two names that share their first 64 scalars are recorded as one.
- **Of names already stored, only a board record's own name is cut,** when it is read. An item's claim, item history entries and the items inside a board record are read from a file as written, and Put back writes a record's claim back as it is. A claim made before this change keeps its full name until it ends, and releasing it needs `force`.
- `list_items` with `agent` compares the text as given, so a filter by an agent's full long name finds nothing; `claimed_by` shows the name to use.
