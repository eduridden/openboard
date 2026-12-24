# Prove that iCloud signing works

2026-12-23 · Status: accepted 2026-12-23 (Julian: "Yes, start", with Julian's own Apple team)

## Goal

A throwaway app saves a dummy record to iCloud on the Mac, and an iPhone app reads it.

## Why

iCloud sync needs a new way of signing the app, and nothing has shown that it works ([study](../10-research/2026-12-23-icloud-sync.md), "Signing and accounts"). The answer decides the design of the whole feature (OBD-36). Julian has a paid Apple developer membership (2026-12-23).

## Decisions needed

| Question | Options | Recommendation | Blocks |
|---|---|---|---|
| Which Apple team owns the iCloud container? | Julian's own team; a work team | His own. A container cannot be deleted or renamed | every task |

## Approach

The proof uses a throwaway project, but the real container, because a container is permanent: "Once you've created a container, you can't delete or rename it" ([Enabling CloudKit in your app](https://developer.apple.com/documentation/cloudkit/enabling-cloudkit-in-your-app)). A second, test-only container would stay in the account for good.

Everything stays in CloudKit's development environment. A record type or field in production cannot be deleted ([Deploying a schema](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema)), so the proof deploys nothing there and sends nothing to TestFlight.

## Files

- The throwaway project: `~/Sites/OpenBoard-signing-test`, outside the repository. It is not committed.
- In the repository, at the end only: a findings note in `docs/10-research/`, and the two "to be proven" lines in the study.
- Not touched: `Sources/`, `Package.swift`, `build.sh`, `dist/`, the real board.

The team ID, container ID, profile and device IDs are not written into any file in the repository (never-line 8 of the [north star](../00-project/north-star.md)).

## Account changes

The proof changes Julian's Apple account: it registers an app ID, an iCloud container, his iPhone and a signing profile. Julian signs in himself and makes these in Xcode. No agent runs `xcodebuild -allowProvisioningUpdates`.

## Done means

- A Mac app built by a script, without an Xcode build, holds the profile and saves one dummy record. Pass or fail.
- An iPhone app, built with Xcode, reads that same record. Pass or fail.
- The findings note says whether the script can make the profile it needs or must take one Xcode made, and whether the iPhone app needs an Xcode project.

## Tasks

| id | task | wave | files | deps | status | commit |
|---|---|---|---|---|---|---|
| 1 | Julian signs in to Xcode (Settings, Accounts) and connects his iPhone | 1 | none | the team decision | to do | |
| 2 | Make the throwaway Mac and iPhone project | 2 | throwaway folder | 1 | to do | |
| 3 | Julian adds iCloud and CloudKit in Xcode and registers the container | 3 | throwaway folder | 2 | to do | |
| 4 | Build and sign the Mac app by script; save one record | 4 | throwaway folder | 3 | to do | |
| 5 | Run the iPhone app; read the record | 5 | throwaway folder | 4 | to do | |
| 6 | Write the findings note | 6 | `docs/10-research/` | 5 | to do | |

## Outcome

Done 2026-12-23; all tasks finished and both checks passed. See the [results](../10-research/2026-12-23-icloud-signing-proof.md). The table above is as planned.

## Open questions

- For the full feature, not this proof: a TestFlight build is expected to use the production environment (not checked against Apple's pages). If it does, the Mac app must use production too, or the two will not see the same board.
- The full feature is High tier. It is scoped after this proof.
