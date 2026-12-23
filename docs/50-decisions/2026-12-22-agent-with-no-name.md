# An agent with no usable name is recorded under a stand-in

2026-12-22 · Status: proposed — the stand-in over a refusal is accepted (choice D3 (a) of the [accepted plan](../60-plans/2026-12-22-make-it-solid.md): the lead's pick, accepted by Julian). The wording and the rules for cleaning a name are proposed by the lead and builder. Replaced in part by [releasing a claim, and names that read as the person](2026-12-23-agent-names-and-release.md): the "the user" rule and the claim remembered by name, both marked below.

## Context

The agent's name is whatever its app sends, and it may be empty. An empty name recorded the change as the user's, merged an agent's rewrite of the notes into the user's own history entry, and made a claim release itself. A name of "the user" reads in an answer like the user. This is finding M3 of the [codebase scan](../10-research/2026-12-22-codebase-scan.md).

## Decision

- **Stand-in, not a refusal.** A name is never refused, and no call fails because of it.
- **The stand-in is `unnamed agent`** (proposed). It is used for a missing name too, which was `agent` before.
- **A name is cleaned** (proposed): control, format and other invisible characters go, runs of white space and line breaks become one space, and the ends are trimmed.
- **Not usable:** a cleaned name that is empty, has no letter or digit (emoji only, for example), or is "the user" in any letter case. The earlier usable name then stays, or the stand-in if there has been none. *(The "the user" part is replaced by the [2026-12-23 record](2026-12-23-agent-names-and-release.md).)*
- **No length cap.** The size limits are still to be set by Julian. Replaced on 2026-12-23: Julian set 64 characters ([decision](2026-12-23-agent-names-and-release.md)).
- **A claim is remembered with the name it was made under,** so an agent whose name changes keeps its own claim. *(Replaced by the [2026-12-23 record](2026-12-23-agent-names-and-release.md): a claim is remembered by its own id. An agent whose name changes still keeps it.)*

## Consequences

- No agent change is recorded as the user's from now on. Entries already written with no name cannot be corrected.
- Other names that read like a person are not caught.
- A claim made before this change by an agent that sent no name is held by `agent`, so it shows as another agent's. Taking it over needs `force`.
