# iCloud sync, and an iPhone and iPad app

2026-12-23 · Status: accepted — decided by Julian, wording approved by Julian, written by the lead

## Context

Julian wants OpenBoard on an iPhone and an iPad, with the same board as the Mac. The north star ruled out the network, sync and other platforms. The options are in the [iCloud sync study](../10-research/2026-12-23-icloud-sync.md).

## Decision

- OpenBoard gets an iPhone and iPad app that shares the board through iCloud.
- One person, one iCloud account. The board is never shared with another account.
- The only network use allowed is CloudKit's private database, from the apps. The MCP server stays offline.
- The work is not tied to a phase: it may be built now.
- The [north star](../00-project/north-star.md) was changed in the name, the headline, the users line, priority 5, the phase text, measure 9, never-line 4 and "Out of scope".

Which Apple API to use is not decided. The study proposes `CKSyncEngine`.

## Consequences

- Sync needs a paid Apple developer membership and a change to how the app is signed. The signing steps are still to be proven.
- Sync can be built before the app is made solid.
- The code makes no network call today, so the [cybersecurity docs](../cybersecurity.md) stay as they are until sync is built. They change in the same commit as the sync code.
