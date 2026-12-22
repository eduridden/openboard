# OpenBoard — controls mapping and evidence

Companion to [cybersecurity.md](cybersecurity.md). Each control links to the code, test or doc that proves it.

OpenBoard is a personal tool with no outside review (Julian, 2026-12-22), so the tables below are left empty. They are filled only if Julian asks for the mapping.

## ASD Essential Eight

| Strategy | How OpenBoard meets it | Evidence |
|---|---|---|

## Privacy Act — Australian Privacy Principles

| Principle | How OpenBoard meets it | Evidence |
|---|---|---|

## ISO/IEC 27001:2022 Annex A and the ISM

| Control | How OpenBoard meets it | Evidence |
|---|---|---|

## Evidence

| Area | Where |
|---|---|
| Agents' project, lane, label and module changes are recorded under their name (W6) | `Sources/BoardKit/BoardHistory.swift`, `Sources/BoardKit/Agents.swift`; `Tests/BoardKitTests/BoardHistoryTests.swift`, `Tests/AgentTests/ActingTests.swift` |
| An import cannot add to or rewrite the board history of a project already on the board; a spoiled record refuses the file | `Sources/BoardKit/BoardFile.swift`, `Sources/BoardKit/BoardHistory.swift`; `Tests/BoardKitTests/BoardHistoryTests.swift` |
| An older copy refuses the newer library (format 16) | `Sources/BoardKit/BoardFile.swift`; [decision](50-decisions/2026-12-22-board-history.md) |
