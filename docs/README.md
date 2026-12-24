# OpenBoard docs

The index. Every doc is listed here with one line; update this file in the same commit as any doc change. Folders are numbered in reading order; split a doc at about 250 lines.

| Folder | Holds |
|---|---|
| `00-project/` | What OpenBoard is for, its north star, how it is documented, working conventions |
| `10-research/` | What we measured or learned studying something outside the repo |
| `20-architecture/` | How it is built |
| `30-components/` | One doc per shipped component |
| `40-runbooks/` | Step-by-step operations |
| `50-decisions/` | One dated decision each |
| `60-plans/` | Plans and specs written before a build |
| `70-guides/` | How-to guides for the person using the app |
| `75-usertests/` | Manual test scripts, one per feature |
| `80-retros/` | Retros |
| `90-archive/` | Retired docs, kept verbatim with restore steps |

## Security

- [cybersecurity.md](cybersecurity.md) — how OpenBoard is secured, its strengths, how it is designed against attack, and its weaknesses and open risks
- [cybersecurity-controls.md](cybersecurity-controls.md) — companion: the controls mapped to the ASD Essential Eight, the Australian Privacy Principles and ISO 27001:2022 Annex A, with evidence links

## 00-project

- [overview.md](00-project/overview.md) — start here: what is known about OpenBoard, and what Julian still has to set
- [north-star.md](00-project/north-star.md) — the goal, priorities, measures and never-lines, built with Julian *(only Julian changes it)*
- [documentation.md](00-project/documentation.md) — how OpenBoard is documented
- [conventions.md](00-project/conventions.md) — short working rules for the public repository, secrets, code, agents and branches

## 10-research

- [2026-12-22-codebase-scan.md](10-research/2026-12-22-codebase-scan.md) — read-only scan of the whole codebase before the north star: the gaps found, graded, and what has no test
- [2026-12-22-app-intents.md](10-research/2026-12-22-app-intents.md) — study of Apple's App Intents (Siri, Shortcuts, Spotlight) with a build test: an app built without Xcode cannot offer an action today; ideas proposed, none decided
- [2026-12-23-app-intents-proofs.md](10-research/2026-12-23-app-intents-proofs.md) — the build recipe for actions, and the hand checks that passed
- [2026-12-23-icloud-sync.md](10-research/2026-12-23-icloud-sync.md) — study of Apple's ways to sync through iCloud: CKSyncEngine fits best and needs a paid membership; sync accepted as a goal, design still proposed
- [2026-12-23-icloud-signing-proof.md](10-research/2026-12-23-icloud-signing-proof.md) — signing test results: a script-signed Mac app saves to iCloud and an iPhone reads it; the profile must come from Xcode (OBD-36)

## 50-decisions

- [README.md](50-decisions/README.md) — the format and the list of decisions
- [2026-12-23-import-preview.md](50-decisions/2026-12-23-import-preview.md) — an import says what it will replace or drop before it writes, and drops typed notes for what it brings in; accepted in part
- [2026-12-23-quoted-names-and-blanks.md](50-decisions/2026-12-23-quoted-names-and-blanks.md) — refusals quote board names, archived items refuse link and image changes, blank-drawing names fold to a space; proposed

## 60-plans

- [README.md](60-plans/README.md) — the plan format and the list of plans
- [2026-12-22-make-it-solid.md](60-plans/2026-12-22-make-it-solid.md) — accepted 2026-12-22: clear the 19 backlog items (OBD-1 to OBD-19) in six waves, with the decisions Julian must still make; waves 1 (69883c3) and 2 (ee9547d) merged; wave 3, the bug wave, merged (d75c3e1)
- [2026-12-22-solid-wave-1-brief.md](60-plans/2026-12-22-solid-wave-1-brief.md) — scope brief for wave 1: seven builders, file owners and acceptance criteria; merged (69883c3), hand checks reported done by Julian, result tables blank
- [2026-12-22-solid-wave-2-brief.md](60-plans/2026-12-22-solid-wave-2-brief.md) — scope brief for wave 2: recorded agent changes and the Agent Changes window, format 16, export gaps and the hand-check scripts; merged (ee9547d), no hand script run
- [2026-12-23-solid-wave-3-brief.md](60-plans/2026-12-23-solid-wave-3-brief.md) — scope brief for wave 3: the seven backlog bugs, four builders, acceptance criteria and questions for Julian; approved by Julian, merged (d75c3e1), hand scripts not run
- [2026-12-23-solid-wave-4-brief.md](60-plans/2026-12-23-solid-wave-4-brief.md) — scope brief for wave 4: import warning, server refusals, blank names and a faster Agent Changes window; merged (42c8ef7), testing reported passed by Julian (2026-12-23)
- [2026-12-23-icloud-signing-test.md](60-plans/2026-12-23-icloud-signing-test.md) — done 2026-12-23: a throwaway app proved iCloud signing before sync is designed (OBD-36)
- [2026-12-23-icloud-sync-ios-brief.md](60-plans/2026-12-23-icloud-sync-ios-brief.md) — accepted scope brief: iCloud sync and an iPhone and iPad app, with the threat model (OBD-36)
- [2026-12-23-icloud-sync-ios-criteria.md](60-plans/2026-12-23-icloud-sync-ios-criteria.md) — its acceptance criteria, AC-1 to AC-42
- [2026-12-23-icloud-sync-ios-parity.md](60-plans/2026-12-23-icloud-sync-ios-parity.md) — its list of each Mac feature on iPad and iPhone
- [2026-12-23-app-intents-actions.md](60-plans/2026-12-23-app-intents-actions.md) — accepted plan: add, move, archive and list-in-progress actions in Spotlight and Shortcuts; High tier
- [2026-12-23-app-intents.md](50-decisions/2026-12-23-app-intents.md) — decision: a shortcut's change is recorded as "Shortcuts"; no Siri phrases

## 30-components

- [TEMPLATE.md](30-components/TEMPLATE.md) — the shape of a component doc
- [app-intents.md](30-components/app-intents.md) — the actions in Spotlight and Shortcuts

## 70-guides

- [README.md](70-guides/README.md) — the list of how-to guides

## 75-usertests

- [README.md](75-usertests/README.md) — the list of manual test scripts
- [2026-12-22-ask-before-delete.md](75-usertests/2026-12-22-ask-before-delete.md) — test script: every delete or remove asks first
- [2026-12-22-newer-file-message.md](75-usertests/2026-12-22-newer-file-message.md) — test script: the advice for each load failure, and an agent with no name
- [2026-12-22-notes-failed-save.md](75-usertests/2026-12-22-notes-failed-save.md) — test script: typed notes survive a failed save
- [2026-12-22-board-history.md](75-usertests/2026-12-22-board-history.md) — test script: agents' changes are recorded, and an older file is upgraded to format 16
- [2026-12-22-agent-changes-window.md](75-usertests/2026-12-22-agent-changes-window.md) — test script: the Agent Changes window and Put back
- [2026-12-22-export-missing-image.md](75-usertests/2026-12-22-export-missing-image.md) — test script: an export says which images it left out
- [2026-12-22-hand-checks-app.md](75-usertests/2026-12-22-hand-checks-app.md) — test script: dragging cards, images, Quick Look and the notes editor
- [2026-12-22-hand-checks-agent-apps.md](75-usertests/2026-12-22-hand-checks-agent-apps.md) — test script: the three agent apps read and change a sample board
- [2026-12-23-missing-board-file.md](75-usertests/2026-12-23-missing-board-file.md) — test script: a missing board file is refused, and a new folder still takes an import
- [2026-12-23-names-and-release.md](75-usertests/2026-12-23-names-and-release.md) — test script: agent names that read as you, and releasing a claim
- [2026-12-23-menu-keys.md](75-usertests/2026-12-23-menu-keys.md) — test script: menu commands act only from the main window
- [2026-12-23-settings-and-quit.md](75-usertests/2026-12-23-settings-and-quit.md) — test script: Project Settings and quitting keep what an agent saved
- [2026-12-23-settings-tabs.md](75-usertests/2026-12-23-settings-tabs.md) — test script: the Lanes, Labels and Modules tabs keep what an agent saved
- [2026-12-23-import-confirm.md](75-usertests/2026-12-23-import-confirm.md) — test script: an import asks before it writes
- [2026-12-23-app-intents-read.md](75-usertests/2026-12-23-app-intents-read.md) — test script: the sample app and the list action
- [2026-12-23-app-intents-write.md](75-usertests/2026-12-23-app-intents-write.md) — test script: add, move and archive from Shortcuts
- [2026-12-23-archived-and-blank-names.md](75-usertests/2026-12-23-archived-and-blank-names.md) — test script: archived items refuse link and image changes, quoted names, blank names
- [2026-12-23-agent-changes-1000.md](75-usertests/2026-12-23-agent-changes-1000.md) — test script: the Agent Changes window on 1,000 records
