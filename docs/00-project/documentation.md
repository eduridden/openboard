# How OpenBoard is documented

**Status: adopted 2026-12-22 from the owner's standard documentation template (dated 2026-10-29). The record is [the docs-method decision](../50-decisions/2026-12-22-docs-method.md).**

Everything worth knowing lives in `docs/`. If it was said in a chat and matters later, it goes in a doc. For an agent, what is not in the repo does not exist.

## The rules

1. **One meaning, one home.** If two docs could say the same thing, one of them is wrong. Pick the one right folder (table below) and link to it from anywhere else.
2. **A change ships its docs, in the same commit.** A change to behaviour, an interface, a convention or a security boundary updates the doc that describes it. A doc that disagrees with the code is a bug: fix the doc that session.
3. **`docs/README.md` is the index.** Every doc has one line there. Update it in the same commit as any doc added, moved, split or retired.
4. **Split at about 250 lines.** Keep the parent's heading with a one-line summary and a link to the new file, so old anchors still resolve. A verbatim archive is the one exception.
5. **A decision made in conversation is written down the same day**: a decision record, or a line in the next weekly retro if it is small.
6. **Any change to a security boundary updates [`cybersecurity.md`](../cybersecurity.md) and [`cybersecurity-controls.md`](../cybersecurity-controls.md) in the same commit.** Security boundaries: rules, functions, sign-in, roles, CORS, headers, regions, logging, secrets, AI calls, deletion. So does any fix to a weakness those files list. They are for Julian's own use.
7. **Docs refer only to this project.** No other repos, no outside `file:line` references, and no names of the owner's other projects. The one exception is the original OpenBoard project, which this one is a rewrite of and must credit. This repository is public: a doc never holds a personal detail, a home-folder path or real board data.
8. **An outside API fact is cited** to the page it was read from, at an anchor that exists. What the docs do not settle is written as "to be proven", with the step that proves it.
9. **Retiring or moving a doc repoints every link to it in the same commit**, anchors included. `git grep` the old file name across the whole repo.
10. **Plain Australian English.** Short sentences, one idea per paragraph, no filler. Lists for status, comparisons and file lists; prose otherwise. Never guess a pronoun: use they/them.

## Where things live

| Folder | Holds |
|---|---|
| `00-project/` | What OpenBoard is for, its north star, this file, working conventions |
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

- `north-star.md` is changed only by Julian.
- Screenshots of our own screens live in `docs/screenshots/<surface>/`. Docs link to them and never keep a copy.
- Link check: `node scripts/check-doc-links.mjs [folder | file.md]`. It exits 1 on any broken link and skips `90-archive/`.

## Decision records

- One file per decision: `docs/50-decisions/YYYY-MM-DD-short-title.md`, in the format in [`50-decisions/README.md`](../50-decisions/README.md), with its row added to that README. That README is the only list of decisions; `docs/README.md` points to it.
- A decision record documents a choice already made. Work not yet built is a plan.
- It credits each choice to whoever made it. A choice Julian has not made is marked as proposed, not decided.
- Where the north star is silent, take the most secure and simplest option, record it in a decision record and flag it to Julian.

## Component docs

- A component gets a doc in `30-components/` when it ships, copied from [`30-components/TEMPLATE.md`](../30-components/TEMPLATE.md).
- It describes the code as it is, not as planned. Re-read it against the code before you finish.

## Plans and specs

A plan is a short file written before a task is built, so everyone works from the same written contract.

1. One file per plan, `docs/60-plans/YYYY-MM-DD-short-slug.md`, indexed in `docs/60-plans/README.md` and `docs/README.md`.
2. Five parts: the goal in one line; why; the chosen approach, with what else was weighed; the files touched; "done means" lines.
3. **"Done means" lines are checkable.** "The export button downloads a .docx file", not "export works well". Counts come from `docs/10-research/` with a link.
4. A choice only Julian can make goes in a **Decisions needed** section near the top: the question, two or three options, a recommendation, and what it blocks.
5. Every push, every install on the Mac, and every step run against the real board, names Julian.
6. A plan to be built ends in a task table: `id | task | wave | files | deps | status | commit`.
7. **Waves.** A plan with three or more build tasks groups them into waves (global harness rule). Tasks in one wave share no file and run at the same time, one builder per worktree. The plan names its shared files; the lead writes them once at the end of each wave, after merging each branch alone and running the full suites. A task that depends on another goes in a later wave.
8. When the build departs from the plan, update the plan in the same commit, with the reason.
9. A finished plan is stamped at the top: `Status: shipped <commit>`, `superseded by <file>` or `abandoned <reason>`.
10. Short wins. Skip the plan for a change small enough to just do.

## User guides

Guides in `70-guides/` teach a person to finish one task in OpenBoard's screens. The reader is not technical.

1. Title is the task ("Export a note"). Numbered steps in click order, one action each.
2. Never document a feature before it ships. Check the code, not a plan.
3. Every step names a real UI label, checked against the current code.
4. Screenshots only from our own captures. If none exists, say so.
5. One guide, one task. Index it in `70-guides/README.md` and `docs/README.md`.

## User tests

A script in `75-usertests/` is the steps a person follows by hand to test one feature on the local app. Every new or changed feature gets one, in the same branch (global harness).

1. File name `<yyyy-mm-dd>-<feature-slug>.md`.
2. **Start:** the branch, how to build the app, and how to start it on sample data with `OPENBOARD_DATA` (see [conventions.md](conventions.md)).
3. Numbered steps, one action each, with the exact UI label. Each step has an **Expect:** line a tester can tick.
4. Cover the main path, the keyboard path, and one refusal (an input or an agent request that must be refused or turned into an archive).
5. Test data only. End with a result table: date, tester, pass or fail, notes. Index it in `75-usertests/README.md`.

## Runbooks

A runbook in `40-runbooks/` is the steps Julian runs on the real Mac or the real board. Each step is one command or one action, with what to check after it. A runbook never holds a key, token or password.

## Before you finish

- The doc matches the current code, checked by reading the code, not memory.
- `docs/README.md` (and the folder's own README, where it has one) lists every doc touched.
- `node scripts/check-doc-links.mjs` reports 0 broken.
- No doc is over about 250 lines unsplit.
