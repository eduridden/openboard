# Quoted names in refusals, and names that draw blank

2026-12-23 · Status: proposed — the builder's choices under the [wave 4 brief](../60-plans/2026-12-23-solid-wave-4-brief.md), for Julian.

## Context

A refusal to an agent holds names from the board, which anyone with an import file or an agent can write. One could read as the server's own words (OBD-21, [north star](../00-project/north-star.md) never-line 6). An agent's name could also be padded with characters that draw blank (OBD-35). `edit_link`, `rename_image` and `attach_image` changed archived items, which `update_item` refused.

## Decision

**Archived items.** `edit_link`, `rename_image`, `attach_image` and `update_item` refuse with one text from one helper. `attach_image` checks before it reads the file and again under the lock, and removes the file it saved if the write is refused or fails.

**Quoting.** Every project, lane, label, module and image name, link address, item reference and claimer's name that a server refusal takes from the board goes through `quoted`:

1. `BoardChange.shown` puts it on one line.
2. `" “ ” „ ‟ « » ＂ 〝 〞 〟` become `'`.
3. After 80 Unicode scalars it is cut and ends in `…`.
4. It is wrapped in `“ ”`.

Lists hold at most 20 entries, then "and N more". Text the agent itself sent is not quoted. That includes its own name in "Another … conversation".

The library itself refuses a done or archived item at a claim, a second link to one address and a taken project key, with the name as stored. The server checks these first, so that the name an agent sees is quoted. The key is checked both when a project is made and when one is archived or restored, because a save checks it again. The app's messages are unchanged.

**Blanks.** In the name an app gives, private-use and unassigned characters, U+FFFC and the braille blank U+2800 part words as a space does, before the name is cut to 64. No Unicode property means "draws blank", so this is a list.

## Consequences

- Quoting lowers, and does not remove, what a name can say to an agent. Answers that are data, such as `claimed_by` or an item's title, are not quoted.
- The list of blank characters cannot be complete.
- Blanks are folded only where the server takes a name (`Tools.introduce`). Names already stored, or from an import file, keep them.
- No refusal holds a link's title today: the list of links gives addresses.
- A project whose key from a file is taken in another letter case, or is not a usable key, still can't be archived or restored through the server, so `delete_project` is refused too. Loading a file compares keys by exact case and keeps them as they are. Upper-casing them there would end the first of these.
