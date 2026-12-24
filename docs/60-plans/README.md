# Plans and specs

One file per plan, named `YYYY-MM-DD-short-slug.md`, written before a task is built. Rules: [documentation.md § Plans and specs](../00-project/documentation.md#plans-and-specs). Not a decision record — choices already made live in [`docs/50-decisions/`](../50-decisions/README.md).

```
# Title
Date · Status: proposed | accepted <date> | shipped <commit> | superseded by <file> | abandoned <reason>
## Goal        — one line
## Why
## Decisions needed — question, options, recommendation, what it blocks (only if Julian must choose)
## Approach    — what was considered, what was chosen, and why
## Files       — surfaces or files this touches
## Done means  — checkable lines, one per outcome
## Tasks       — id | task | wave | files | deps | status | commit
## Open questions
```

| Date | Plan | Status |
|---|---|---|
| 2026-12-22 | [Make it solid: clear the backlog in waves](2026-12-22-make-it-solid.md) | accepted 2026-12-22; wave 1 merged (69883c3), hand checks reported done; wave 2 merged (ee9547d), testing reported passed and app rebuilt 2026-12-23; wave 3, the bug wave, merged (d75c3e1) |
| 2026-12-23 | [Make it solid, wave 3: the backlog bugs](2026-12-23-solid-wave-3-brief.md) | approved by Julian (2026-12-23); merged (d75c3e1); hand scripts not run (Julian, 2026-12-23) |
| 2026-12-23 | [Make it solid, wave 4: import, refusals, names, history window](2026-12-23-solid-wave-4-brief.md) | Julian asked for the items (2026-12-23); merged (42c8ef7); testing reported passed by Julian (2026-12-23) |
| 2026-12-23 | [Prove that iCloud signing works](2026-12-23-icloud-signing-test.md) | accepted 2026-12-23; done, all checks passed (OBD-36) |
| 2026-12-23 | [OpenBoard actions in Spotlight and Shortcuts](2026-12-23-app-intents-actions.md) | accepted 2026-12-23; High tier; built on a branch, hand tests passed (Julian, 2026-12-24); waiting for merge |
| 2026-12-23 | [iCloud sync, and an iPhone and iPad app: scope brief](2026-12-23-icloud-sync-ios-brief.md) | accepted 2026-12-23; High tier; wave 0 started (OBD-36); [criteria](2026-12-23-icloud-sync-ios-criteria.md), [parity](2026-12-23-icloud-sync-ios-parity.md) |
| 2026-12-22 | [Make it solid, wave 1: scope brief](2026-12-22-solid-wave-1-brief.md) | proposed; built, merged (69883c3); hand checks reported done by Julian (2026-12-22), result tables blank; app rebuilt 2026-12-23 |
| 2026-12-22 | [Make it solid, wave 2: scope brief](2026-12-22-solid-wave-2-brief.md) | proposed; built, merged (ee9547d); testing reported passed by Julian (2026-12-23) |
